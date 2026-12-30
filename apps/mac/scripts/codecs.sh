#!/bin/bash
# Build .build/codecs/libcodecs.dylib from FFmpeg, libopenmpt and Game_Music_Emu. The first run takes a few minutes.
set -euo pipefail
cd "$(dirname "$0")/.."
root=$PWD
work=$root/.build/codecs
sdk=$(xcrun --show-sdk-path)
jobs=$(sysctl -n hw.ncpu)
min=-mmacosx-version-min=14.0
mkdir -p "$work"

fetch() {
  local name=$1 url=$2 sum=$3 file
  [ -d "$work/$name" ] && return
  file=$work/$name.tar
  curl -fsSL -o "$file" "$url"
  echo "$sum  $file" | shasum -a 256 -c - > /dev/null
  mkdir -p "$work/$name.part"
  tar -xf "$file" -C "$work/$name.part" --strip-components 1
  mv "$work/$name.part" "$work/$name"
  rm "$file"
}
fetch ffmpeg-9.1 https://ffmpeg.org/releases/ffmpeg-9.1.tar.xz \
  1a4d394ae63d190a526cd052eb4415c156b5c5e2df37efab41a7de0b8fde2433
# FFmpeg 9.1 refuses the "ICY 200 OK" that SHOUTcast 1 servers answer with. FFmpeg 9.0 took it.
if ! grep -q '"ICY "' "$work/ffmpeg-9.1/libavformat/http.c"; then
  perl -0pi -e 's|(            HTTPStatusLine st;\n)|$1            char icy[1024];\n            if (!strncmp(p, "ICY ", 4)) {\n                snprintf(icy, sizeof(icy), "HTTP/1.0 %s", p + 4);\n                p = icy;\n            }\n|' \
    "$work/ffmpeg-9.1/libavformat/http.c"
  grep -q '"ICY "' "$work/ffmpeg-9.1/libavformat/http.c"
  rm -f "$work"/*/done
fi
fetch openmpt-0.8.11 https://lib.openmpt.org/files/libopenmpt/src/libopenmpt-0.8.11+release.autotools.tar.gz \
  8cb9e1952fa7dc362a31cce97a6c4586de22edf042de427121a8d4919d77e724
fetch gme-0.6.6 https://github.com/libgme/game-music-emu/archive/refs/tags/0.6.6.tar.gz \
  26cc300d0259b694fa228502a51e5cda9c9897d6a82389fb93ce7a261511708d

demuxers=nsv,matroska,avi,asf,flv,mov,mpegps,mpegts,mpegvideo,m4v,h264,hevc,ogg,ape,wv,tta,ac3,eac3,dts,dtshd,truehd,mlp,flac,mp3,aac,wav,aiff,au,caf,dsf,iff,amr
decoders=vp3,vp5,vp6,vp6a,vp6f,vp8,vp9,av1,h264,hevc,h263,h263p,flv,mpeg4,msmpeg4v1,msmpeg4v2,msmpeg4v3,wmv1,wmv2,wmv3,vc1,mpeg1video,mpeg2video,mjpeg,theora,rawvideo
decoders+=,aac,aac_latm,mp1float,mp2float,mp3float,ac3,eac3,dca,truehd,mlp,opus,vorbis,flac,alac,speex,wmav1,wmav2,wmapro,wmavoice,wmalossless,ape,wavpack,tta,amrnb,amrwb,nellymoser
decoders+=,dsd_lsbf,dsd_msbf,dsd_lsbf_planar,dsd_msbf_planar,dst,adpcm_ms,adpcm_ima_wav,adpcm_swf,pcm_u8,pcm_s8,pcm_u16le,pcm_s16le,pcm_s16be,pcm_s24le,pcm_s24be,pcm_s32le,pcm_s32be,pcm_f32le,pcm_f32be,pcm_f64le,pcm_f64be,pcm_alaw,pcm_mulaw,pcm_dvd,pcm_bluray
parsers=h264,hevc,vp3,vp8,vp9,av1,h263,mpeg4video,mpegvideo,vc1,aac,aac_latm,ac3,dca,mlp,opus,vorbis,flac,mpegaudio,amr
accelerators=h264_videotoolbox,hevc_videotoolbox,vp9_videotoolbox,av1_videotoolbox

libraries() {
  local arch=$1 host=$2 out=$work/$1
  [ -f "$out/done" ] && return
  mkdir -p "$out/ffmpeg" "$out/openmpt" "$out/gme"
  local cross=()
  [ "$arch" = "$(uname -m)" ] || cross=(--enable-cross-compile)
  [ "$arch" = x86_64 ] && cross+=(--disable-x86asm)
  cd "$out/ffmpeg"
  "$work/ffmpeg-9.1/configure" --prefix="$out" --arch="$arch" --target-os=darwin --cc="clang -arch $arch" \
    ${cross[@]+"${cross[@]}"} --extra-cflags="$min" --extra-ldflags="$min" --enable-pic --optflags=-Os --disable-autodetect \
    --disable-programs --disable-doc --disable-debug --disable-avdevice --disable-avfilter --disable-everything \
    --enable-videotoolbox --enable-securetransport --enable-zlib --enable-protocol=file,http,https,tcp,tls \
    --enable-demuxer=$demuxers --enable-decoder=$decoders --enable-parser=$parsers --enable-hwaccel=$accelerators \
    --enable-bsf=vp9_superframe_split,av1_frame_merge,extract_extradata,h264_mp4toannexb,hevc_mp4toannexb > configure.log
  make -j"$jobs" > make.log 2>&1
  make install > install.log 2>&1
  cd "$out/openmpt"
  "$work/openmpt-0.8.11/configure" --host="$host-apple-darwin" --prefix="$out" --disable-shared --enable-static --with-pic \
    --disable-openmpt123 --disable-examples --disable-tests --disable-doxygen-doc --without-mpg123 --without-ogg \
    --without-vorbis --without-vorbisfile --without-portaudio --without-portaudiocpp --without-pulseaudio \
    --without-sndfile --without-flac PKG_CONFIG=false ZLIB_CFLAGS="-I$sdk/usr/include" ZLIB_LIBS=-lz \
    CC="clang -arch $arch" CXX="clang++ -arch $arch" CFLAGS="-Os $min" CXXFLAGS="-Os $min" LDFLAGS="$min" > configure.log 2>&1
  make -j"$jobs" > make.log 2>&1
  make install > install.log 2>&1
  cmake -S "$work/gme-0.6.6" -B "$out/gme" -DCMAKE_BUILD_TYPE=MinSizeRel -DCMAKE_INSTALL_PREFIX="$out" \
    -DCMAKE_OSX_ARCHITECTURES="$arch" -DCMAKE_OSX_DEPLOYMENT_TARGET=14.0 -DCMAKE_POSITION_INDEPENDENT_CODE=ON \
    -DGME_BUILD_SHARED=OFF -DGME_BUILD_STATIC=ON -DGME_BUILD_EXAMPLES=OFF -DGME_BUILD_TESTING=OFF \
    -DGME_YM2612_EMU=GENS -DZLIB_INCLUDE_DIR="$sdk/usr/include" -DZLIB_LIBRARY="$sdk/usr/lib/libz.tbd" > "$out/gme/cmake.log" 2>&1
  cmake --build "$out/gme" -j"$jobs" > "$out/gme/make.log" 2>&1
  cmake --install "$out/gme" > "$out/gme/install.log" 2>&1
  touch "$out/done"
  cd "$root"
}
libraries arm64 aarch64
libraries x86_64 x86_64

library=$work/libcodecs.dylib
if [ ! -f "$library" ] || [ -n "$(find Codecs scripts/codecs.sh -newer "$library" -type f)" ]; then
  for arch in arm64 x86_64; do
    clang -arch $arch -O2 -fobjc-arc -Wall $min -I"$work/$arch/include" -dynamiclib -install_name @rpath/libcodecs.dylib \
      -Wl,-exported_symbol,'_codec_*' -Wl,-dead_strip Codecs/codecs.c \
      "$work/$arch/lib/"{libavformat,libavcodec,libswresample,libswscale,libavutil,libopenmpt,libgme}.a \
      -lc++ -lz -framework CoreFoundation -framework CoreVideo -framework CoreMedia -framework VideoToolbox \
      -framework Security -o "$work/$arch/libcodecs.dylib"
  done
  lipo -create "$work/arm64/libcodecs.dylib" "$work/x86_64/libcodecs.dylib" -output "$library"
  strip -x "$library"
fi
