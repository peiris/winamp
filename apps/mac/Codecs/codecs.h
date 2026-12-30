#include <CoreVideo/CoreVideo.h>
#include <stdbool.h>
#include <stdint.h>

typedef struct Codec Codec;

typedef struct {
  double duration;
  double rate;
  int channels;
  int kbps;
  int songs;
  int rotation;
  bool seekable;
  bool live;
  bool pictures;
} CodecInfo;

Codec *_Nonnull codec_create(void);
// Everything below runs on one thread at a time, except codec_cancel, codec_picture, codec_show and codec_serial.
int codec_open(Codec *_Nonnull codec, const char *_Nonnull address, int song, bool pictures, char *_Nonnull problem, int size);
void codec_cancel(Codec *_Nonnull codec);
void codec_free(Codec *_Nonnull codec);
CodecInfo codec_info(Codec *_Nonnull codec);
int codec_tag(Codec *_Nonnull codec, const char *_Nonnull name, char *_Nonnull text, int size);
int codec_read(Codec *_Nonnull codec, float *_Nonnull left, float *_Nonnull right, int capacity, double *_Nonnull time);
int codec_seek(Codec *_Nonnull codec, double time);

void codec_show(Codec *_Nonnull codec, bool shown);
int codec_serial(Codec *_Nonnull codec);
// 1 with a picture, 0 when none has arrived yet, -1 after the last one.
int codec_picture(
  Codec *_Nonnull codec, bool hurry, CVPixelBufferRef _Nullable *_Nonnull picture, double *_Nonnull time, int *_Nonnull serial);
