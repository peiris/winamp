#include "codecs.h"

#include <gme/gme.h>
#include <libavcodec/avcodec.h>
#include <libavformat/avformat.h>
#include <libavutil/avstring.h>
#include <libavutil/display.h>
#include <libavutil/imgutils.h>
#include <libavutil/opt.h>
#include <libavutil/pixdesc.h>
#include <libopenmpt/libopenmpt.h>
#include <libswresample/swresample.h>
#include <libswscale/swscale.h>
#include <pthread.h>
#include <stdatomic.h>
#include <string.h>
#include <strings.h>

enum { GAME_RATE = 44100, MODULE_RATE = 48000, WAITING_BYTES = 64 << 20 };
static const double GAP = 0.5, DEFAULT_SONG = 150, FADE = 8;

typedef struct Waiting {
  AVPacket *packet;
  double shift;
  struct Waiting *next;
} Waiting;

struct Codec {
  atomic_bool cancelled;
  CodecInfo info;

  openmpt_module *module;
  Music_Emu *game;
  int song;

  AVFormatContext *format;
  AVIOContext *connection;
  AVCodecContext *audio, *video;
  AVStream *sound, *picture;
  AVFrame *frame;
  AVPacket *packet;
  SwrContext *resampler;
  AVChannelLayout from;
  int fromRate, fromFormat;
  double origin, shift, next, target, landing;
  bool placed, drained, finished;
  int64_t *keys, resume, beginning;
  int keyCount;

  float *pending[2];
  int pendingStart, pendingCount, pendingSize;

  pthread_mutex_t lock, drawing;
  Waiting *first, *last;
  size_t waitingBytes;
  atomic_bool shown, ended;
  atomic_int serial;
  int drawnSerial;
  bool drainedPictures;
  AVFrame *drawn;
  struct SwsContext *scaler;
  CVPixelBufferPoolRef pool;
  int poolWidth, poolHeight;
  OSType poolType;
  double pictureTime, pictureShift;
};

Codec *codec_create(void) {
  Codec *c = calloc(1, sizeof *c);
  if (!c) abort();
  c->resume = -1;
  pthread_mutex_init(&c->lock, NULL);
  pthread_mutex_init(&c->drawing, NULL);
  av_log_set_level(AV_LOG_QUIET);
  return c;
}

void codec_cancel(Codec *c) { atomic_store(&c->cancelled, true); }

static void drop_waiting(Codec *c) {
  while (c->first) {
    Waiting *next = c->first->next;
    av_packet_free(&c->first->packet);
    free(c->first);
    c->first = next;
  }
  c->last = NULL;
  c->waitingBytes = 0;
}

void codec_free(Codec *c) {
  drop_waiting(c);
  if (c->module) openmpt_module_destroy(c->module);
  if (c->game) gme_delete(c->game);
  avcodec_free_context(&c->audio);
  avcodec_free_context(&c->video);
  avformat_close_input(&c->format);
  avio_closep(&c->connection);
  av_frame_free(&c->frame);
  av_frame_free(&c->drawn);
  av_packet_free(&c->packet);
  swr_free(&c->resampler);
  av_channel_layout_uninit(&c->from);
  sws_freeContext(c->scaler);
  if (c->pool) CVPixelBufferPoolRelease(c->pool);
  free(c->pending[0]);
  free(c->pending[1]);
  free(c->keys);
  pthread_mutex_destroy(&c->lock);
  pthread_mutex_destroy(&c->drawing);
  free(c);
}

CodecInfo codec_info(Codec *c) { return c->info; }

static int interrupted(void *context) { return atomic_load(&((Codec *)context)->cancelled); }

static bool one_of(const char *kind, const char *list) {
  size_t length = strlen(kind);
  for (const char *at = list; length && (at = strcasestr(at, kind)); at += length)
    if ((at == list || at[-1] == ' ') && (at[length] == ' ' || !at[length])) return true;
  return false;
}

static float *room(Codec *c, int extra) {
  if (!c->pendingCount) c->pendingStart = 0;
  int end = c->pendingStart + c->pendingCount;
  if (extra < 0 || extra > 1 << 24) return NULL;
  if (end + extra > c->pendingSize) {
    for (int i = 0; i < 2; i++) {
      float *grown = realloc(c->pending[i], (size_t)(end + extra) * sizeof(float));
      if (!grown) return NULL;
      c->pending[i] = grown;
    }
    c->pendingSize = end + extra;
  }
  return c->pending[0] + end;
}

static void silence(Codec *c, double seconds) {
  int count = (int)(seconds * c->info.rate);
  if (count <= 0 || !room(c, count)) return;
  for (int i = 0; i < 2; i++)
    memset(c->pending[i] + c->pendingStart + c->pendingCount, 0, (size_t)count * sizeof(float));
  c->pendingCount += count;
}

static double seconds(int64_t stamp, AVRational base) { return stamp == AV_NOPTS_VALUE ? NAN : (double)stamp * av_q2d(base); }

static void keep_picture(Codec *c) {
  pthread_mutex_lock(&c->lock);
  while (c->waitingBytes > WAITING_BYTES && c->first) {
    Waiting *old = c->first;
    c->first = old->next;
    c->waitingBytes -= (size_t)old->packet->size;
    av_packet_free(&old->packet);
    free(old);
  }
  if (!c->first) c->last = NULL;
  Waiting *item = calloc(1, sizeof *item);
  AVPacket *packet = av_packet_alloc();
  if (item && packet) {
    av_packet_move_ref(packet, c->packet);
    item->packet = packet;
    item->shift = c->shift;
    c->waitingBytes += (size_t)packet->size;
    if (c->last) c->last->next = item;
    else c->first = item;
    c->last = item;
  } else {
    free(item);
    av_packet_free(&packet);
    av_packet_unref(c->packet);
  }
  pthread_mutex_unlock(&c->lock);
}

// Places decoded sound on the clock. Short errors in the time stamps move the clock, and real gaps become silence.
static void place(Codec *c, double time) {
  if (isnan(time)) {
    if (!c->placed) c->next = c->landing;
    c->placed = true;
    return;
  }
  time += c->shift;
  if (!c->placed) {
    c->placed = true;
    c->next = time;
    if (isnan(c->target) && time > 0.02 && time < 10) {
      c->next = 0;
      silence(c, time);
    }
    return;
  }
  double expected = c->next + c->pendingCount / c->info.rate;
  double gap = time - expected;
  if (fabs(gap) < GAP) {
    c->next += gap;
  } else if (gap > 0 && (gap < 10 || (!c->info.live && time < c->info.duration + 1))) {
    silence(c, fmin(gap, 60));
    c->next = time - c->pendingCount / c->info.rate;
  } else {
    c->shift -= gap;
  }
}

static void take_sound(Codec *c) {
  AVFrame *frame = c->frame;
  if (frame->nb_samples <= 0 || frame->sample_rate <= 0) return;
  if (!c->info.rate) {
    int rate = frame->sample_rate;
    while (rate > 192000) rate /= 2;
    c->info.rate = rate < 8000 ? 8000 : rate;
    c->info.channels = frame->ch_layout.nb_channels == 1 ? 1 : 2;
  }
  if (!c->resampler || c->fromRate != frame->sample_rate || c->fromFormat != frame->format ||
      av_channel_layout_compare(&c->from, &frame->ch_layout)) {
    AVChannelLayout stereo = AV_CHANNEL_LAYOUT_STEREO;
    AVChannelLayout layout = {0};
    if (frame->ch_layout.order == AV_CHANNEL_ORDER_UNSPEC) av_channel_layout_default(&layout, frame->ch_layout.nb_channels);
    else av_channel_layout_copy(&layout, &frame->ch_layout);
    swr_free(&c->resampler);
    int failed = swr_alloc_set_opts2(
      &c->resampler, &stereo, AV_SAMPLE_FMT_FLTP, (int)c->info.rate, &layout, frame->format, frame->sample_rate, 0, NULL);
    // One channel keeps its level instead of losing 3 dB in both speakers.
    if (failed >= 0 && layout.nb_channels == 1) {
      const double same[2] = {1, 1};
      swr_set_matrix(c->resampler, same, 1);
    }
    if (failed >= 0) failed = swr_init(c->resampler);
    av_channel_layout_uninit(&layout);
    if (failed < 0) {
      swr_free(&c->resampler);
      return;
    }
    av_channel_layout_uninit(&c->from);
    av_channel_layout_copy(&c->from, &frame->ch_layout);
    c->fromRate = frame->sample_rate;
    c->fromFormat = frame->format;
  }
  place(c, seconds(frame->best_effort_timestamp, c->sound->time_base) - c->origin);
  int most = swr_get_out_samples(c->resampler, frame->nb_samples);
  if (most <= 0 || !room(c, most)) return;
  int end = c->pendingStart + c->pendingCount;
  uint8_t *out[2] = {(uint8_t *)(c->pending[0] + end), (uint8_t *)(c->pending[1] + end)};
  int made = swr_convert(c->resampler, out, most, (const uint8_t **)frame->extended_data, frame->nb_samples);
  if (made > 0) c->pendingCount += made;
  if (!isnan(c->target)) {
    int early = (int)fmin(c->pendingCount, fmax(0, (c->target - c->next) * c->info.rate));
    c->pendingStart += early;
    c->pendingCount -= early;
    c->next += early / c->info.rate;
    if (c->pendingCount) c->target = NAN;
  }
}

static void decode_sound(Codec *c) {
  while (avcodec_receive_frame(c->audio, c->frame) >= 0) {
    take_sound(c);
    av_frame_unref(c->frame);
  }
}

static bool advance(Codec *c) {
  int problem = av_read_frame(c->format, c->packet);
  if (problem == AVERROR(EAGAIN)) return true;
  if (problem < 0) {
    if (c->audio && !c->drained) {
      c->drained = true;
      avcodec_send_packet(c->audio, NULL);
      decode_sound(c);
    }
    atomic_store(&c->ended, true);
    return c->pendingCount > 0;
  }
  // The NSV reader still hands out what it read before a seek.
  if (c->resume >= 0) {
    if (c->packet->stream_index != c->picture->index || c->packet->dts != c->resume) {
      av_packet_unref(c->packet);
      return true;
    }
    c->resume = -1;
  }
  if (c->sound && c->packet->stream_index == c->sound->index) {
    if (c->audio && avcodec_send_packet(c->audio, c->packet) >= 0) decode_sound(c);
  } else if (c->picture && c->packet->stream_index == c->picture->index) {
    if (!c->audio) {
      int64_t stamp = c->packet->dts == AV_NOPTS_VALUE ? c->packet->pts : c->packet->dts;
      double time = seconds(stamp, c->picture->time_base) - c->origin;
      double length = seconds(c->packet->duration ? c->packet->duration : 1, c->picture->time_base);
      if (!c->placed) {
        c->next = isnan(c->target) ? 0 : c->target;
        c->placed = true;
        c->target = NAN;
      }
      double end = (isnan(time) ? c->next + c->pendingCount / c->info.rate : time + c->shift) + length;
      double gap = end - c->next - c->pendingCount / c->info.rate;
      if (gap > 10 && c->info.live) c->shift -= gap;
      else silence(c, fmin(gap, 60));
    }
    if (atomic_load(&c->shown)) {
      keep_picture(c);
      return true;
    }
  }
  av_packet_unref(c->packet);
  return true;
}

static enum AVPixelFormat choose_format(AVCodecContext *context, const enum AVPixelFormat *formats) {
  for (const enum AVPixelFormat *f = formats; *f != AV_PIX_FMT_NONE; f++)
    if (*f == AV_PIX_FMT_VIDEOTOOLBOX) return *f;
  for (const enum AVPixelFormat *f = formats; *f != AV_PIX_FMT_NONE; f++)
    if (!(av_pix_fmt_desc_get(*f)->flags & AV_PIX_FMT_FLAG_HWACCEL)) return *f;
  return AV_PIX_FMT_NONE;
}

static AVCodecContext *decoder(AVStream *stream) {
  const AVCodec *codec = avcodec_find_decoder(stream->codecpar->codec_id);
  AVCodecContext *context = codec ? avcodec_alloc_context3(codec) : NULL;
  if (!context) return NULL;
  context->max_pixels = 8192 * 4608;
  if (avcodec_parameters_to_context(context, stream->codecpar) < 0) {
    avcodec_free_context(&context);
    return NULL;
  }
  context->pkt_timebase = stream->time_base;
  if (codec->type == AVMEDIA_TYPE_VIDEO) {
    context->thread_count = 0;
    for (int i = 0;; i++) {
      const AVCodecHWConfig *config = avcodec_get_hw_config(codec, i);
      if (!config) break;
      if (config->device_type != AV_HWDEVICE_TYPE_VIDEOTOOLBOX) continue;
      if (av_hwdevice_ctx_create(&context->hw_device_ctx, AV_HWDEVICE_TYPE_VIDEOTOOLBOX, NULL, NULL, 0) >= 0)
        context->get_format = choose_format;
      break;
    }
  }
  if (avcodec_open2(context, codec, NULL) < 0) avcodec_free_context(&context);
  return context;
}

// NSV marks sync points as key frames when they aren't, so ask the On2 frame itself.
static bool is_key(AVStream *stream, const AVPacket *packet) {
  switch (stream->codecpar->codec_id) {
    case AV_CODEC_ID_VP3:
    case AV_CODEC_ID_VP5:
    case AV_CODEC_ID_VP6: return packet->size > 0 && !(packet->data[0] & 0x80);
    default: return packet->flags & AV_PKT_FLAG_KEY;
  }
}

// Many NSV files carry no index and no length, so read through the file once to find both.
static void index_nsv(Codec *c, const char *path) {
  AVStream *stream = c->picture ? c->picture : c->sound;
  FILE *file = fopen(path, "rb");
  if (!file) return;
  int64_t end = 0;
  int room = 0;
  while (!interrupted(c) && av_read_frame(c->format, c->packet) >= 0) {
    if (c->packet->stream_index == stream->index && c->packet->dts != AV_NOPTS_VALUE) {
      end = c->packet->dts;
      // A frame follows a short BEEF header or a longer NSVs one. The first packet stands in for a missing first key frame.
      if (c->packet->pos >= 7 && (is_key(stream, c->packet) || !c->keyCount)) {
        uint8_t mark[2] = {0};
        bool brief = !fseeko(file, c->packet->pos - 7, SEEK_SET) && fread(mark, 1, 2, file) == 2 && mark[0] == 0xEF && mark[1] == 0xBE;
        if (c->keyCount == room) {
          room = room ? room * 2 : 256;
          int64_t *grown = realloc(c->keys, (size_t)room * sizeof *grown);
          if (!grown) {
            av_packet_unref(c->packet);
            break;
          }
          c->keys = grown;
        }
        int64_t start = c->packet->pos - (brief ? 7 : 24);
        av_add_index_entry(stream, start < 0 ? 0 : start, end, 0, 0, AVINDEX_KEYFRAME);
        c->keys[c->keyCount++] = end;
      }
    }
    av_packet_unref(c->packet);
  }
  fclose(file);
  if (!c->info.duration) c->info.duration = seconds(end, stream->time_base);
  av_seek_frame(c->format, stream->index, c->keyCount ? c->keys[0] : 0, AVSEEK_FLAG_BACKWARD);
}

static int open_stream(Codec *c, const char *address, bool pictures) {
  bool remote = !strncmp(address, "http", 4);
  c->format = avformat_alloc_context();
  c->frame = av_frame_alloc();
  c->drawn = av_frame_alloc();
  c->packet = av_packet_alloc();
  if (!c->format || !c->frame || !c->drawn || !c->packet) return AVERROR(ENOMEM);
  c->format->interrupt_callback = (AVIOInterruptCB){interrupted, c};
  const AVInputFormat *kind = NULL;
  AVDictionary *options = NULL;
  av_dict_set(&options, "protocol_whitelist", remote ? "http,https,tcp,tls" : "file", 0);
  if (remote) {
    av_dict_set(&options, "user_agent", "Winamp/1.0", 0);
    av_dict_set(&options, "tls_verify", "1", 0);
    av_dict_set(&options, "rw_timeout", "15000000", 0);
    av_dict_set(&options, "reconnect", "1", 0);
    av_dict_set(&options, "reconnect_streamed", "1", 0);
    av_dict_set(&options, "reconnect_delay_max", "4", 0);
    av_dict_set(&options, "probesize", "600000", 0);
    av_dict_set(&options, "analyzeduration", "2000000", 0);
  }
  char *local = remote ? NULL : av_asprintf("file:%s", address);
  int problem = 0;
  if (remote) {
    problem = avio_open2(&c->connection, address, AVIO_FLAG_READ, &c->format->interrupt_callback, &options);
    if (problem < 0) {
      av_dict_free(&options);
      return problem;
    }
    c->format->pb = c->connection;
    char *type = NULL;
    av_opt_get(c->connection, "mime_type", AV_OPT_SEARCH_CHILDREN, (uint8_t **)&type);
    if (type && strcasestr(type, "nsv")) kind = av_find_input_format("nsv");
    av_free(type);
  }
  problem = avformat_open_input(&c->format, remote ? address : local, kind, &options);
  av_free(local);
  av_dict_free(&options);
  if (problem < 0) return problem;
  c->beginning = c->format->pb ? avio_tell(c->format->pb) : 0;
  if ((problem = avformat_find_stream_info(c->format, NULL)) < 0) return problem;

  int sound = av_find_best_stream(c->format, AVMEDIA_TYPE_AUDIO, -1, -1, NULL, 0);
  int picture = av_find_best_stream(c->format, AVMEDIA_TYPE_VIDEO, -1, -1, NULL, 0);
  if (sound >= 0) c->sound = c->format->streams[sound];
  if (picture >= 0 && !(c->format->streams[picture]->disposition & (AV_DISPOSITION_ATTACHED_PIC | AV_DISPOSITION_STILL_IMAGE)))
    c->picture = c->format->streams[picture];
  for (unsigned i = 0; i < c->format->nb_streams; i++)
    if (c->format->streams[i] != c->sound && c->format->streams[i] != c->picture) c->format->streams[i]->discard = AVDISCARD_ALL;

  int64_t length = c->format->pb ? avio_size(c->format->pb) : 0;
  c->info.live = remote && length <= 0;
  c->info.seekable = !c->info.live && c->format->pb && c->format->pb->seekable & AVIO_SEEKABLE_NORMAL;
  if (!c->info.live && c->format->duration > 0) c->info.duration = (double)c->format->duration / AV_TIME_BASE;
  if (!remote && !strcmp(c->format->iformat->name, "nsv")) index_nsv(c, address);
  c->origin = c->format->start_time == AV_NOPTS_VALUE ? 0 : (double)c->format->start_time / AV_TIME_BASE;
  int64_t bits = c->format->bit_rate;
  char *radio = NULL;
  if (remote && c->format->pb && av_opt_get(c->format->pb, "icy_metadata_headers", AV_OPT_SEARCH_CHILDREN, (uint8_t **)&radio) >= 0 && radio) {
    char *rate = strcasestr(radio, "icy-br:");
    if (rate) bits = atoll(rate + 7) * 1000;
  }
  av_free(radio);
  if (bits <= 0 && c->info.duration > 0 && length > 0) bits = (int64_t)((double)length * 8 / c->info.duration);
  if (bits <= 0 && c->sound) bits = c->sound->codecpar->bit_rate;
  c->info.kbps = (int)av_clip64(bits / 1000, 0, 99999);

  if (c->sound) c->audio = decoder(c->sound);
  if (c->picture) c->video = decoder(c->picture);
  c->info.pictures = c->video != NULL;
  if (c->info.pictures) {
    const AVPacketSideData *turn = av_packet_side_data_get(
      c->picture->codecpar->coded_side_data, c->picture->codecpar->nb_coded_side_data, AV_PKT_DATA_DISPLAYMATRIX);
    double angle = turn && turn->size >= 9 * sizeof(int32_t) ? av_display_rotation_get((const int32_t *)turn->data) : 0;
    c->info.rotation = isnan(angle) ? 0 : ((int)lround(-angle / 90) * 90 % 360 + 360) % 360;
  }
  if (!c->audio && !c->video) return AVERROR_DECODER_NOT_FOUND;
  atomic_store(&c->shown, pictures && c->info.pictures);
  c->target = NAN;
  if (!c->audio) {
    c->info.rate = 44100;
    c->info.channels = 2;
  }
  // The first samples show the real rate, which HE-AAC keeps out of its headers.
  while (!c->pendingCount && advance(c)) {
    if (interrupted(c)) return AVERROR_EXIT;
  }
  if (!c->pendingCount) return AVERROR_INVALIDDATA;
  c->info.songs = 1;
  return 0;
}

static const char *modules = "mod xm s3m it mptm mtm 669 stm ult med okt far amf dmf psm umx";
static const char *games = "nsf nsfe spc gbs vgm vgz gym hes kss ay sap";

static int open_module(Codec *c, const char *path) {
  FILE *file = fopen(path, "rb");
  if (!file) return -1;
  void *data = malloc(64 << 20);
  size_t size = data ? fread(data, 1, 64 << 20, file) : 0;
  fclose(file);
  if (size) c->module = openmpt_module_create_from_memory2(data, size, openmpt_log_func_silent, NULL, NULL, NULL, NULL, NULL, NULL);
  free(data);
  if (!c->module) return -1;
  c->info.duration = openmpt_module_get_duration_seconds(c->module);
  if (!(c->info.duration > 0) || !isfinite(c->info.duration)) return -1;
  c->info.rate = MODULE_RATE;
  c->info.kbps = (int)((double)size * 0.008 / c->info.duration);
  c->info.songs = 1;
  return 0;
}

static int start_song(Codec *c, int song) {
  gme_info_t *about = NULL;
  if (gme_track_info(c->game, &about, song)) return -1;
  double length = about->play_length > 0 ? about->play_length / 1000.0 : DEFAULT_SONG;
  gme_free_info(about);
  if (gme_start_track(c->game, song)) return -1;
  c->info.duration = fmin(length + FADE, 24 * 3600);
  gme_set_fade(c->game, (int)((c->info.duration - FADE) * 1000));
  return 0;
}

static int open_game(Codec *c, const char *path, int song) {
  if (gme_open_file(path, &c->game, GAME_RATE) || !c->game) return -1;
  c->info.songs = gme_track_count(c->game);
  if (song < 0 || song >= c->info.songs || start_song(c, song)) return -1;
  c->song = song;
  c->info.rate = GAME_RATE;
  FILE *file = fopen(path, "rb");
  if (file) {
    fseeko(file, 0, SEEK_END);
    c->info.kbps = (int)((double)ftello(file) * 0.008 / c->info.duration);
    fclose(file);
  }
  return 0;
}

int codec_open(Codec *c, const char *address, int song, bool pictures, char *problem, int size) {
  const char *dot = strrchr(address, '.');
  const char *kind = dot ? dot + 1 : "";
  bool remote = !strncmp(address, "http", 4);
  c->info.channels = 2;
  c->info.seekable = true;
  if (!remote && (one_of(kind, modules) || one_of(kind, games))) {
    if ((one_of(kind, modules) ? open_module(c, address) : open_game(c, address, song)) == 0) return 0;
    snprintf(problem, (size_t)size, "This file is damaged or isn’t music.");
    return -1;
  }
  c->info.seekable = false;
  c->info.rate = 0;
  int failed = open_stream(c, address, pictures);
  if (failed == AVERROR_DECODER_NOT_FOUND) snprintf(problem, (size_t)size, "This kind of sound or video isn’t supported.");
  else if (failed == AVERROR_INVALIDDATA) snprintf(problem, (size_t)size, "This file is damaged or isn’t music or video.");
  else if (failed < 0) av_strerror(failed, problem, (size_t)size);
  return failed < 0 ? -1 : 0;
}

static int copy(const char *value, char *text, int size) {
  if (!value || !*value) return 0;
  snprintf(text, (size_t)size, "%s", value);
  return 1;
}

int codec_tag(Codec *c, const char *name, char *text, int size) {
  if (c->module) {
    const char *value = openmpt_module_get_metadata(c->module, name);
    int found = copy(value, text, size);
    if (value) openmpt_free_string(value);
    return found;
  }
  if (c->game) {
    gme_info_t *about = NULL;
    if (gme_track_info(c->game, &about, c->song)) return 0;
    const char *value = !strcmp(name, "title") ? about->song : !strcmp(name, "artist") ? about->author
      : !strcmp(name, "album") ? about->game : NULL;
    int found = copy(value, text, size);
    gme_free_info(about);
    return found;
  }
  if (!strcmp(name, "playing")) {
    char *packet = NULL;
    if (!c->format->pb || av_opt_get(c->format->pb, "icy_metadata_packet", AV_OPT_SEARCH_CHILDREN, (uint8_t **)&packet) < 0 || !packet)
      return 0;
    int found = 0;
    char *start = strstr(packet, "StreamTitle='");
    if (start) {
      start += 13;
      char *end = strstr(start, "';");
      if (!end) end = strrchr(start, '\'');
      if (end) *end = 0;
      found = copy(start, text, size);
    }
    av_free(packet);
    return found;
  }
  AVDictionaryEntry *entry = av_dict_get(c->format->metadata, name, NULL, 0);
  if (!entry && c->sound) entry = av_dict_get(c->sound->metadata, name, NULL, 0);
  return entry ? copy(entry->value, text, size) : 0;
}

static int give(Codec *c, float *left, float *right, int capacity, double *time) {
  int count = c->pendingCount < capacity ? c->pendingCount : capacity;
  memcpy(left, c->pending[0] + c->pendingStart, (size_t)count * sizeof(float));
  memcpy(right, c->pending[1] + c->pendingStart, (size_t)count * sizeof(float));
  *time = c->next;
  c->pendingStart += count;
  c->pendingCount -= count;
  c->next += count / c->info.rate;
  return count;
}

int codec_read(Codec *c, float *left, float *right, int capacity, double *time) {
  if (interrupted(c)) return 0;
  if (c->module) {
    *time = openmpt_module_get_position_seconds(c->module);
    return (int)openmpt_module_read_float_stereo(c->module, MODULE_RATE, (size_t)capacity, left, right);
  }
  if (c->game) {
    if (gme_track_ended(c->game)) return 0;
    short block[2048];
    *time = gme_tell(c->game) / 1000.0;
    int count = 0;
    while (count + 1024 <= capacity) {
      if (gme_play(c->game, 2048, block)) break;
      for (int i = 0; i < 1024; i++) {
        left[count + i] = block[i * 2] / 32768.0f;
        right[count + i] = block[i * 2 + 1] / 32768.0f;
      }
      count += 1024;
    }
    return count;
  }
  while (!c->pendingCount) {
    if (c->finished || interrupted(c)) return 0;
    if (!advance(c)) c->finished = true;
  }
  return give(c, left, right, capacity, time);
}

int codec_seek(Codec *c, double time) {
  if (!c->info.seekable) return -1;
  if (c->module) {
    openmpt_module_set_position_seconds(c->module, time);
    return 0;
  }
  if (c->game) return gme_seek(c->game, (int)(time * 1000)) ? -1 : 0;
  AVStream *stream = c->picture ? c->picture : c->sound;
  // These have no index of key frames, and broadcasts send one every second or two.
  bool blind = c->picture && !c->keyCount && !strncmp(c->format->iformat->name, "mpeg", 4);
  double from = blind ? fmax(0, time - 2) : time;
  int64_t stamp = (int64_t)((from + c->origin) / av_q2d(stream->time_base));
  for (int i = c->keyCount; i-- > 0;)
    if (c->keys[i] <= stamp || !i) {
      stamp = c->keys[i];
      break;
    }
  // In a file without an index, time 0 lands behind the first key frame.
  bool opening = from <= 0 && (blind || !strcmp(c->format->iformat->name, "flv"));
  int failed = opening ? av_seek_frame(c->format, -1, c->beginning, AVSEEK_FLAG_BYTE) : -1;
  if (failed < 0) failed = av_seek_frame(c->format, stream->index, stamp, AVSEEK_FLAG_BACKWARD);
  if (failed < 0) failed = av_seek_frame(c->format, -1, (int64_t)((from + c->origin) * AV_TIME_BASE), AVSEEK_FLAG_BACKWARD);
  if (failed < 0) return -1;
  if (c->audio) avcodec_flush_buffers(c->audio);
  swr_free(&c->resampler);
  c->pendingCount = 0;
  c->placed = c->drained = c->finished = false;
  c->shift = 0;
  c->resume = c->keyCount && c->picture ? stamp : -1;
  c->target = time;
  c->landing = c->keyCount ? (double)stamp * av_q2d(stream->time_base) - c->origin : time;
  pthread_mutex_lock(&c->lock);
  drop_waiting(c);
  atomic_store(&c->ended, false);
  atomic_fetch_add(&c->serial, 1);
  pthread_mutex_unlock(&c->lock);
  return 0;
}

void codec_show(Codec *c, bool shown) {
  atomic_store(&c->shown, shown && c->info.pictures);
  if (shown) return;
  pthread_mutex_lock(&c->lock);
  drop_waiting(c);
  pthread_mutex_unlock(&c->lock);
}

int codec_serial(Codec *c) { return atomic_load(&c->serial); }

static CVPixelBufferRef convert(Codec *c, AVFrame *frame) {
  if (frame->format == AV_PIX_FMT_VIDEOTOOLBOX) return CVPixelBufferRetain((CVPixelBufferRef)frame->data[3]);
  const AVPixFmtDescriptor *about = av_pix_fmt_desc_get(frame->format);
  if (!about || frame->width < 2 || frame->height < 2) return NULL;
  bool full = frame->color_range == AVCOL_RANGE_JPEG || !strncmp(about->name, "yuvj", 4);
  OSType type = full ? kCVPixelFormatType_420YpCbCr8BiPlanarFullRange : kCVPixelFormatType_420YpCbCr8BiPlanarVideoRange;
  int width = frame->width & ~1, height = frame->height & ~1;
  if (!c->pool || c->poolWidth != width || c->poolHeight != height || c->poolType != type) {
    if (c->pool) CVPixelBufferPoolRelease(c->pool);
    c->pool = NULL;
    const void *keys[] = {
      kCVPixelBufferPixelFormatTypeKey, kCVPixelBufferWidthKey, kCVPixelBufferHeightKey, kCVPixelBufferIOSurfacePropertiesKey};
    CFNumberRef numbers[] = {
      CFNumberCreate(NULL, kCFNumberSInt32Type, &type), CFNumberCreate(NULL, kCFNumberIntType, &width),
      CFNumberCreate(NULL, kCFNumberIntType, &height)};
    CFDictionaryRef empty = CFDictionaryCreate(NULL, NULL, NULL, 0, &kCFTypeDictionaryKeyCallBacks, &kCFTypeDictionaryValueCallBacks);
    const void *values[] = {numbers[0], numbers[1], numbers[2], empty};
    CFDictionaryRef wanted = CFDictionaryCreate(NULL, keys, values, 4, &kCFTypeDictionaryKeyCallBacks, &kCFTypeDictionaryValueCallBacks);
    CVPixelBufferPoolCreate(NULL, NULL, wanted, &c->pool);
    CFRelease(wanted);
    CFRelease(empty);
    for (int i = 0; i < 3; i++) CFRelease(numbers[i]);
    if (!c->pool) return NULL;
    c->poolWidth = width;
    c->poolHeight = height;
    c->poolType = type;
  }
  c->scaler = sws_getCachedContext(
    c->scaler, frame->width, frame->height, frame->format, width, height, AV_PIX_FMT_NV12, SWS_BILINEAR, NULL, NULL, NULL);
  if (!c->scaler) return NULL;
  bool wide = frame->colorspace == AVCOL_SPC_BT709 || (frame->colorspace == AVCOL_SPC_UNSPECIFIED && height >= 720);
  const int *matrix = sws_getCoefficients(wide ? SWS_CS_ITU709 : SWS_CS_ITU601);
  bool rgb = about->flags & AV_PIX_FMT_FLAG_RGB;
  sws_setColorspaceDetails(c->scaler, matrix, rgb || full, matrix, full, 0, 1 << 16, 1 << 16);
  CVPixelBufferRef buffer = NULL;
  if (CVPixelBufferPoolCreatePixelBuffer(NULL, c->pool, &buffer) || !buffer) return NULL;
  CVPixelBufferLockBaseAddress(buffer, 0);
  uint8_t *planes[4] = {CVPixelBufferGetBaseAddressOfPlane(buffer, 0), CVPixelBufferGetBaseAddressOfPlane(buffer, 1)};
  int strides[4] = {(int)CVPixelBufferGetBytesPerRowOfPlane(buffer, 0), (int)CVPixelBufferGetBytesPerRowOfPlane(buffer, 1)};
  sws_scale(c->scaler, (const uint8_t *const *)frame->data, frame->linesize, 0, frame->height, planes, strides);
  CVPixelBufferUnlockBaseAddress(buffer, 0);
  CVBufferSetAttachment(
    buffer, kCVImageBufferYCbCrMatrixKey,
    wide ? kCVImageBufferYCbCrMatrix_ITU_R_709_2 : kCVImageBufferYCbCrMatrix_ITU_R_601_4, kCVAttachmentMode_ShouldPropagate);
  CVBufferSetAttachment(
    buffer, kCVImageBufferColorPrimariesKey, kCVImageBufferColorPrimaries_ITU_R_709_2, kCVAttachmentMode_ShouldPropagate);
  CVBufferSetAttachment(
    buffer, kCVImageBufferTransferFunctionKey, kCVImageBufferTransferFunction_ITU_R_709_2, kCVAttachmentMode_ShouldPropagate);
  return buffer;
}

static void set_shape(CVPixelBufferRef buffer, AVRational shape) {
  if (shape.num <= 0 || shape.den <= 0 || shape.num == shape.den) return;
  const void *keys[] = {kCVImageBufferPixelAspectRatioHorizontalSpacingKey, kCVImageBufferPixelAspectRatioVerticalSpacingKey};
  CFNumberRef values[] = {CFNumberCreate(NULL, kCFNumberIntType, &shape.num), CFNumberCreate(NULL, kCFNumberIntType, &shape.den)};
  CFDictionaryRef ratio = CFDictionaryCreate(
    NULL, keys, (const void **)values, 2, &kCFTypeDictionaryKeyCallBacks, &kCFTypeDictionaryValueCallBacks);
  CVBufferSetAttachment(buffer, kCVImageBufferPixelAspectRatioKey, ratio, kCVAttachmentMode_ShouldPropagate);
  CFRelease(ratio);
  CFRelease(values[0]);
  CFRelease(values[1]);
}

int codec_picture(Codec *c, bool hurry, CVPixelBufferRef *picture, double *time, int *serial) {
  *picture = NULL;
  if (!c->video) return -1;
  pthread_mutex_lock(&c->drawing);
  int result = 0;
  while (!interrupted(c)) {
    pthread_mutex_lock(&c->lock);
    int current = atomic_load(&c->serial);
    pthread_mutex_unlock(&c->lock);
    if (current != c->drawnSerial) {
      avcodec_flush_buffers(c->video);
      c->drawnSerial = current;
      c->drainedPictures = false;
    }
    c->video->skip_frame = hurry ? AVDISCARD_NONREF : AVDISCARD_DEFAULT;
    int got = avcodec_receive_frame(c->video, c->drawn);
    if (got >= 0) {
      double stamp = seconds(c->drawn->best_effort_timestamp, c->picture->time_base) - c->origin + c->pictureShift;
      double rate = av_q2d(c->picture->avg_frame_rate);
      if (isnan(stamp)) stamp = c->pictureTime + 1 / (rate > 0 && isfinite(rate) ? rate : 25);
      c->pictureTime = stamp;
      CVPixelBufferRef buffer = convert(c, c->drawn);
      AVRational shape = av_guess_sample_aspect_ratio(c->format, c->picture, c->drawn);
      av_frame_unref(c->drawn);
      if (!buffer) continue;
      set_shape(buffer, shape);
      *picture = buffer;
      *time = stamp;
      *serial = current;
      result = 1;
      break;
    }
    if (got == AVERROR_EOF) {
      result = -1;
      break;
    }
    pthread_mutex_lock(&c->lock);
    Waiting *item = current == atomic_load(&c->serial) ? c->first : NULL;
    bool over = !item && atomic_load(&c->ended) && current == atomic_load(&c->serial);
    if (item) {
      c->first = item->next;
      if (!c->first) c->last = NULL;
      c->waitingBytes -= (size_t)item->packet->size;
    }
    pthread_mutex_unlock(&c->lock);
    if (item) {
      c->pictureShift = item->shift;
      avcodec_send_packet(c->video, item->packet);
      av_packet_free(&item->packet);
      free(item);
    } else if (over && !c->drainedPictures) {
      c->drainedPictures = true;
      avcodec_send_packet(c->video, NULL);
    } else {
      result = over ? -1 : 0;
      break;
    }
  }
  pthread_mutex_unlock(&c->drawing);
  return result;
}
