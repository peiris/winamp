#pragma once
#include <stddef.h>
#include <stdint.h>

// codecs.c hands pictures to macOS as Core Video buffers. web.c draws them itself, so these only let that code compile.
typedef uint32_t OSType;
typedef const void *CFNumberRef, *CFDictionaryRef;
typedef void *CVPixelBufferRef, *CVPixelBufferPoolRef;
enum {
  kCVPixelFormatType_420YpCbCr8BiPlanarFullRange,
  kCVPixelFormatType_420YpCbCr8BiPlanarVideoRange,
  kCFNumberSInt32Type,
  kCFNumberIntType,
  kCVAttachmentMode_ShouldPropagate,
};
static const int kCFTypeDictionaryKeyCallBacks, kCFTypeDictionaryValueCallBacks;
static const void *const kCVPixelBufferPixelFormatTypeKey, *const kCVPixelBufferWidthKey, *const kCVPixelBufferHeightKey,
  *const kCVPixelBufferIOSurfacePropertiesKey, *const kCVImageBufferPixelAspectRatioHorizontalSpacingKey,
  *const kCVImageBufferPixelAspectRatioVerticalSpacingKey;

static inline CFDictionaryRef CFDictionaryCreate(
  const void *allocator, const void **keys, const void **values, long count, const void *keyKind, const void *valueKind) {
  return NULL;
}

#define CFNumberCreate(...) NULL
#define CFRelease(...) ((void)0)
#define CVPixelBufferRetain(buffer) (buffer)
#define CVPixelBufferPoolCreate(...) ((void)0)
#define CVPixelBufferPoolRelease(...) ((void)0)
#define CVPixelBufferPoolCreatePixelBuffer(...) 1
#define CVPixelBufferLockBaseAddress(...) ((void)0)
#define CVPixelBufferUnlockBaseAddress(...) ((void)0)
#define CVPixelBufferGetBaseAddressOfPlane(...) NULL
#define CVPixelBufferGetBytesPerRowOfPlane(...) 0
#define CVBufferSetAttachment(...) ((void)0)
