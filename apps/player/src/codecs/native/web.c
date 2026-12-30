#include "codecs.c"

#include <emscripten.h>

enum { BLOCK = 8192, BEHIND = 1, AHEAD = 20 };

static Codec *codec;
static AVDictionary *tags;
static float sound[2][BLOCK];
static int soundStart, soundEnd;
static double soundTime;
static double results[8];
static char problem[256];

static struct {
  bool held, drained, begun;
  double time, length, from;
  int serial, width, height;
  struct SwsContext *scaler;
  uint8_t *pixels;
} video;

EMSCRIPTEN_KEEPALIVE double *web_results(void) { return results; }
EMSCRIPTEN_KEEPALIVE char *web_problem(void) { return problem; }

static void tag(const char *name, const char *value) {
  if (value && *value) av_dict_set(&tags, name, value, AV_DICT_DONT_OVERWRITE);
}

static void module_tag(const char *name, const char *key) {
  const char *value = openmpt_module_get_metadata(codec->module, key);
  tag(name, value);
  if (value) openmpt_free_string(value);
}

static void collect_tags(void) {
  if (codec->module) {
    module_tag("title", "title");
    module_tag("artist", "artist");
    module_tag("date", "date");
    module_tag("comment", "message");
    module_tag("format", "type_long");
  } else if (codec->game) {
    gme_info_t *about = NULL;
    if (gme_track_info(codec->game, &about, codec->song)) return;
    tag("title", about->song);
    tag("artist", about->author);
    tag("album", about->game);
    tag("copyright", about->copyright);
    tag("comment", about->comment);
    tag("format", about->system);
    gme_free_info(about);
  } else {
    AVStream *main = codec->sound ? codec->sound : codec->picture;
    tag("format", avcodec_get_name(main->codecpar->codec_id));
    const AVCodecDescriptor *about = avcodec_descriptor_get(main->codecpar->codec_id);
    if (about && about->long_name) av_dict_set(&tags, "format", about->long_name, 0);
    const AVDictionaryEntry *entry = NULL;
    while ((entry = av_dict_iterate(codec->format->metadata, entry))) tag(entry->key, entry->value);
    if (codec->sound)
      while ((entry = av_dict_iterate(codec->sound->metadata, entry))) tag(entry->key, entry->value);
  }
}

EMSCRIPTEN_KEEPALIVE int web_open(const char *path, int song, bool pictures) {
  codec = codec_create();
  if (codec_open(codec, path, song, pictures, problem, sizeof problem)) return -1;
  CodecInfo info = codec_info(codec);
  if (!(info.rate >= 1000 && info.rate <= 1e6)) {
    snprintf(problem, sizeof problem, "This file is damaged or isn’t music or video.");
    return -1;
  }
  collect_tags();
  results[0] = info.duration;
  results[1] = info.rate;
  results[2] = info.channels;
  results[3] = info.kbps;
  results[4] = info.songs;
  results[5] = info.pictures;
  results[6] = info.rotation;
  return 0;
}

EMSCRIPTEN_KEEPALIVE const char *web_tag(int index, bool value) {
  const AVDictionaryEntry *entry = NULL;
  do entry = av_dict_iterate(tags, entry);
  while (entry && index--);
  return entry ? value ? entry->value : entry->key : NULL;
}

EMSCRIPTEN_KEEPALIVE const uint8_t *web_cover(void) {
  for (unsigned i = 0; codec->format && i < codec->format->nb_streams; i++) {
    AVStream *stream = codec->format->streams[i];
    if (!(stream->disposition & AV_DISPOSITION_ATTACHED_PIC) || stream->attached_pic.size <= 0) continue;
    results[0] = stream->attached_pic.size;
    return stream->attached_pic.data;
  }
  return NULL;
}

EMSCRIPTEN_KEEPALIVE double web_song_length(int song) {
  gme_info_t *about = NULL;
  if (!codec->game || gme_track_info(codec->game, &about, song)) return 0;
  double length = about->play_length > 0 ? about->play_length / 1000.0 : DEFAULT_SONG;
  gme_free_info(about);
  return fmin(length + FADE, 24 * 3600);
}

EMSCRIPTEN_KEEPALIVE float *web_sound(int channel) { return sound[channel]; }

EMSCRIPTEN_KEEPALIVE int web_read(int count) {
  if (soundStart == soundEnd) {
    soundStart = 0;
    soundEnd = codec_read(codec, sound[0], sound[1], BLOCK, &soundTime);
    if (soundEnd < 0) soundEnd = 0;
  }
  if (count > soundEnd - soundStart) count = soundEnd - soundStart;
  results[0] = soundTime + soundStart / codec->info.rate;
  results[1] = soundStart;
  soundStart += count;
  return count;
}

static double packet_time(const AVPacket *packet, double shift) {
  int64_t stamp = packet->pts == AV_NOPTS_VALUE ? packet->dts : packet->pts;
  return seconds(stamp, codec->picture->time_base) - codec->origin + shift;
}

static bool reach_key(double time) {
  bool found = false;
  while (!codec->last || packet_time(codec->last->packet, codec->last->shift) < time) {
    if (atomic_load(&codec->ended) || codec->waitingBytes > WAITING_BYTES / 2 || !advance(codec)) break;
  }
  for (Waiting *item = codec->first; item && !found; item = item->next)
    found = is_key(codec->picture, item->packet) && packet_time(item->packet, item->shift) <= time;
  return found;
}

EMSCRIPTEN_KEEPALIVE int web_seek(double time) {
  if (codec_seek(codec, time)) return -1;
  // codec_seek steps back 2 seconds in broadcast files, and theirs can be further apart.
  bool blind = codec->video && !codec->keyCount && !strncmp(codec->format->iformat->name, "mpeg", 4);
  for (double back = 4; blind && back <= 64 && !reach_key(time) && time > back / 2; back *= 2) {
    if (codec_seek(codec, fmax(0, time - back))) return -1;
    codec->target = codec->landing = time;
  }
  video.from = time;
  soundStart = soundEnd = 0;
  return 0;
}

static void drop_first(void) {
  Waiting *item = codec->first;
  codec->first = item->next;
  if (!codec->first) codec->last = NULL;
  codec->waitingBytes -= (size_t)item->packet->size;
  av_packet_free(&item->packet);
  free(item);
}

static void catch_up(double until) {
  Waiting *key = NULL;
  for (Waiting *item = codec->first; item; item = item->next) {
    double time = packet_time(item->packet, item->shift);
    if (time > until) break;
    if (is_key(codec->picture, item->packet) && time > video.time + BEHIND) key = item;
  }
  if (!key) return;
  while (codec->first != key) drop_first();
  avcodec_flush_buffers(codec->video);
}

// Handles the planar formats nearly every video uses. Several times faster than swscale without assembly.
static bool draw_planar(const AVFrame *frame, const AVPixFmtDescriptor *about, const int *matrix, bool full, uint8_t *pixels) {
  int depth = about->comp[0].depth, shift = depth - 8, width = frame->width;
  if (!(about->flags & AV_PIX_FMT_FLAG_PLANAR) || about->flags & (AV_PIX_FMT_FLAG_RGB | AV_PIX_FMT_FLAG_BE) || about->nb_components < 3 ||
      about->comp[1].plane != 1 || about->comp[2].plane != 2 || about->comp[0].shift || about->log2_chroma_w > 1 || shift < 0 || shift > 4)
    return false;
  // swscale states these in 16.16 fixed point for limited range.
  int brightness = full ? 1 << 13 : 9535, black = full ? 0 : 16, scale = full ? 224 : 255;
  int red = matrix[0] * scale / 255 >> 3, blue = matrix[1] * scale / 255 >> 3;
  int greenBlue = matrix[2] * scale / 255 >> 3, greenRed = matrix[3] * scale / 255 >> 3;
  size_t stride = FFALIGN((size_t)width, 16) + 32;
  int16_t *rows = av_malloc(stride * 3 * sizeof *rows);
  if (!rows) return false;
  int16_t *restrict luma = rows, *restrict u = rows + stride, *restrict v = rows + stride * 2;
  for (int y = 0; y < frame->height; y++) {
    int half = y >> about->log2_chroma_h;
    const uint8_t *lines[3] = {
      frame->data[0] + y * frame->linesize[0], frame->data[1] + half * frame->linesize[1], frame->data[2] + half * frame->linesize[2]};
    if (shift) {
      const uint16_t *a = (const uint16_t *)lines[0], *b = (const uint16_t *)lines[1], *c = (const uint16_t *)lines[2];
      for (int x = 0; x < width; x++) luma[x] = (int16_t)(a[x] >> shift);
      if (about->log2_chroma_w)
        for (int x = 0; x < (width + 1) >> 1; x++) {
          u[x * 2] = u[x * 2 + 1] = (int16_t)(b[x] >> shift);
          v[x * 2] = v[x * 2 + 1] = (int16_t)(c[x] >> shift);
        }
      else
        for (int x = 0; x < width; x++) {
          u[x] = (int16_t)(b[x] >> shift);
          v[x] = (int16_t)(c[x] >> shift);
        }
    } else {
      for (int x = 0; x < width; x++) luma[x] = lines[0][x];
      if (about->log2_chroma_w)
        for (int x = 0; x < (width + 1) >> 1; x++) {
          u[x * 2] = u[x * 2 + 1] = lines[1][x];
          v[x * 2] = v[x * 2 + 1] = lines[2][x];
        }
      else
        for (int x = 0; x < width; x++) {
          u[x] = lines[1][x];
          v[x] = lines[2][x];
        }
    }
    uint32_t *restrict out = (uint32_t *)pixels + (size_t)y * (size_t)width;
    for (int x = 0; x < width; x++) {
      int light = (luma[x] - black) * brightness + (1 << 12), cb = u[x] - 128, cr = v[x] - 128;
      int r = (light + red * cr) >> 13, g = (light - greenBlue * cb - greenRed * cr) >> 13, b = (light + blue * cb) >> 13;
      r = r < 0 ? 0 : r > 255 ? 255 : r;
      g = g < 0 ? 0 : g > 255 ? 255 : g;
      b = b < 0 ? 0 : b > 255 ? 255 : b;
      out[x] = (uint32_t)(r | g << 8 | b << 16) | 0xff000000u;
    }
  }
  av_free(rows);
  return true;
}

static bool draw(void) {
  AVFrame *frame = codec->drawn;
  const AVPixFmtDescriptor *about = av_pix_fmt_desc_get(frame->format);
  if (!about || frame->width < 1 || frame->height < 1) return false;
  if (video.width != frame->width || video.height != frame->height) {
    av_freep(&video.pixels);
    video.pixels = av_malloc((size_t)frame->width * (size_t)frame->height * 4 + 64);
    if (!video.pixels) return false;
    video.width = frame->width;
    video.height = frame->height;
  }
  bool full = frame->color_range == AVCOL_RANGE_JPEG || !strncmp(about->name, "yuvj", 4);
  bool wide = frame->colorspace == AVCOL_SPC_BT709 || (frame->colorspace == AVCOL_SPC_UNSPECIFIED && frame->height >= 720);
  const int *matrix = sws_getCoefficients(wide ? SWS_CS_ITU709 : SWS_CS_ITU601);
  if (!draw_planar(frame, about, matrix, full, video.pixels)) {
    video.scaler = sws_getCachedContext(
      video.scaler, frame->width, frame->height, frame->format, frame->width, frame->height, AV_PIX_FMT_RGBA, SWS_BILINEAR, NULL,
      NULL, NULL);
    if (!video.scaler) return false;
    sws_setColorspaceDetails(video.scaler, matrix, full || about->flags & AV_PIX_FMT_FLAG_RGB, matrix, 1, 0, 1 << 16, 1 << 16);
    uint8_t *planes[4] = {video.pixels};
    int strides[4] = {frame->width * 4};
    if (sws_scale(video.scaler, (const uint8_t *const *)frame->data, frame->linesize, 0, frame->height, planes, strides) <= 0)
      return false;
  }
  AVRational shape = av_guess_sample_aspect_ratio(codec->format, codec->picture, frame);
  results[0] = video.time;
  results[1] = frame->width;
  results[2] = frame->height;
  results[3] = shape.num > 0 && shape.den > 0 ? av_q2d(shape) : 1;
  return true;
}

// 1 with a picture, 0 when none is due, -1 after the last one.
EMSCRIPTEN_KEEPALIVE int web_picture(double until) {
  if (!codec->video) return -1;
  int serial = codec_serial(codec);
  if (serial != video.serial || !video.begun) {
    avcodec_flush_buffers(codec->video);
    av_frame_unref(codec->drawn);
    video.serial = serial;
    video.begun = true;
    video.held = video.drained = false;
    video.time = video.from;
  }
  while (true) {
    if (video.held) {
      if (video.time > until) return 0;
      video.held = false;
      bool drawn = video.time + video.length > video.from && draw();
      av_frame_unref(codec->drawn);
      if (drawn) return 1;
    }
    int got = avcodec_receive_frame(codec->video, codec->drawn);
    if (got == AVERROR_EOF) return -1;
    if (got >= 0) {
      double rate = av_q2d(codec->picture->avg_frame_rate);
      double stamp = seconds(codec->drawn->best_effort_timestamp, codec->picture->time_base) - codec->origin + codec->pictureShift;
      double length = seconds(codec->drawn->duration, codec->picture->time_base);
      if (!(length > 0)) length = 1 / (rate > 0 && isfinite(rate) ? rate : 25);
      video.time = isnan(stamp) ? video.time + length : stamp;
      video.length = length;
      video.held = true;
      continue;
    }
    if (video.time < until - BEHIND) catch_up(until);
    Waiting *item = codec->first;
    if (item) {
      double time = packet_time(item->packet, item->shift);
      codec->pictureShift = item->shift;
      codec->video->skip_frame = time < fmax(video.from - 0.5, until - BEHIND) ? AVDISCARD_NONREF : AVDISCARD_DEFAULT;
      avcodec_send_packet(codec->video, item->packet);
      drop_first();
    } else if (!atomic_load(&codec->ended) && codec->pendingCount < AHEAD * codec->info.rate) {
      advance(codec);
    } else if (!atomic_load(&codec->ended) || video.drained) {
      return video.drained ? -1 : 0;
    } else {
      video.drained = true;
      avcodec_send_packet(codec->video, NULL);
    }
  }
}

EMSCRIPTEN_KEEPALIVE uint8_t *web_pixels(void) { return video.pixels; }

// Decodes one mono Opus sample of the instrument bank: packets that each follow their 16-bit length.
EMSCRIPTEN_KEEPALIVE float *web_opus(const uint8_t *data, int size, int count) {
  AVCodecContext *context = avcodec_alloc_context3(avcodec_find_decoder(AV_CODEC_ID_OPUS));
  AVPacket *packet = av_packet_alloc();
  AVFrame *frame = av_frame_alloc();
  float *samples = calloc((size_t)count, sizeof *samples);
  int made = 0;
  if (context && packet && frame && samples) {
    context->sample_rate = 48000;
    av_channel_layout_default(&context->ch_layout, 1);
    if (avcodec_open2(context, NULL, NULL) >= 0) {
      for (int at = 0; at + 2 <= size;) {
        int length = data[at] | data[at + 1] << 8;
        at += 2;
        if (length > size - at || av_new_packet(packet, length) < 0) break;
        memcpy(packet->data, data + at, (size_t)length);
        at += length;
        avcodec_send_packet(context, packet);
        av_packet_unref(packet);
        while (avcodec_receive_frame(context, frame) >= 0) {
          int part = frame->nb_samples < count - made ? frame->nb_samples : count - made;
          if (frame->format == AV_SAMPLE_FMT_FLTP) memcpy(samples + made, frame->data[0], (size_t)part * sizeof *samples);
          made += part;
          av_frame_unref(frame);
        }
      }
    }
  }
  avcodec_free_context(&context);
  av_packet_free(&packet);
  av_frame_free(&frame);
  return samples;
}
