#!/bin/bash
# Build src/codecs/codecs.wasm from FFmpeg, libopenmpt and Game_Music_Emu. WORK is where the compiler and sources go.
set -euo pipefail
cd "$(dirname "$0")/.."
root=$PWD
work=${WORK:-$root/.build/codecs}
mac=$root/../mac/Codecs
out=$root/src/codecs
jobs=$(sysctl -n hw.ncpu 2> /dev/null || nproc)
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
fetch emsdk-7.0.5 https://github.com/emscripten-core/emsdk/archive/refs/tags/7.0.5.tar.gz \
  919b7bfd409fcf53f1f438c94b6247b3331c33c0e92e51f8000d1bbe9441795f
fetch ffmpeg-9.1 https://ffmpeg.org/releases/ffmpeg-9.1.tar.xz \
  1a4d394ae63d190a526cd052eb4415c156b5c5e2df37efab41a7de0b8fde2433
fetch openmpt-0.8.11 https://lib.openmpt.org/files/libopenmpt/src/libopenmpt-0.8.11+release.autotools.tar.gz \
  8cb9e1952fa7dc362a31cce97a6c4586de22edf042de427121a8d4919d77e724
fetch gme-0.6.6 https://github.com/libgme/game-music-emu/archive/refs/tags/0.6.6.tar.gz \
  26cc300d0259b694fa228502a51e5cda9c9897d6a82389fb93ce7a261511708d

# Only encoders and fixed-point decoders use these transforms, and they fill 700 KB.
if grep -q list_double_c "$work/ffmpeg-9.1/libavutil/tx.c"; then
  perl -ni -e 'print unless /ff_tx_codelet_list_(double|int32)_c,/' "$work/ffmpeg-9.1/libavutil/tx.c"
  perl -ni -e 'print unless /^\s+tx_(double|int32)\.o/' "$work/ffmpeg-9.1/libavutil/Makefile"
  rm -f "$work/wasm/done"
fi

"$work/emsdk-7.0.5/emsdk" install 7.0.5 > "$work/emsdk.log" 2>&1
"$work/emsdk-7.0.5/emsdk" activate 7.0.5 >> "$work/emsdk.log" 2>&1
export PATH=$work/emsdk-7.0.5/upstream/emscripten:$PATH EM_CONFIG=$work/emsdk-7.0.5/.emscripten

demuxers=nsv,matroska,avi,asf,flv,mov,mpegps,mpegts,mpegvideo,m4v,h264,hevc,ogg,ape,wv,tta,ac3,eac3,dts,dtshd,truehd,mlp,flac,mp3,aac,wav,aiff,au,caf,dsf,iff,amr
decoders=vp3,vp5,vp6,vp6a,vp6f,vp8,vp9,h264,hevc,h263,h263p,flv,mpeg4,msmpeg4v1,msmpeg4v2,msmpeg4v3,wmv1,wmv2,wmv3,vc1,mpeg1video,mpeg2video,mjpeg,theora,rawvideo
decoders+=,aac,aac_latm,mp1float,mp2float,mp3float,ac3,eac3,dca,truehd,mlp,opus,vorbis,flac,alac,speex,wmav1,wmav2,wmapro,wmavoice,wmalossless,ape,wavpack,tta,amrnb,amrwb,nellymoser
decoders+=,dsd_lsbf,dsd_msbf,dsd_lsbf_planar,dsd_msbf_planar,dst,adpcm_ms,adpcm_ima_qt,adpcm_ima_wav,adpcm_swf,pcm_u8,pcm_s8,pcm_u16le,pcm_s16le,pcm_s16be,pcm_s24le,pcm_s24be,pcm_s32le,pcm_s32be,pcm_f32le,pcm_f32be,pcm_f64le,pcm_f64be,pcm_alaw,pcm_mulaw,pcm_dvd,pcm_bluray
parsers=h264,hevc,vp3,vp8,vp9,h263,mpeg4video,mpegvideo,vc1,aac,aac_latm,ac3,dca,mlp,opus,vorbis,flac,mpegaudio,amr
flags="-msimd128 --use-port=zlib"

libs=$work/wasm
if [ ! -f "$libs/done" ]; then
  mkdir -p "$libs/ffmpeg" "$libs/openmpt" "$libs/gme"
  cd "$libs/ffmpeg"
  "$work/ffmpeg-9.1/configure" --prefix="$libs" --enable-cross-compile --target-os=none --arch=wasm32 \
    --cc=emcc --cxx=em++ --ar=emar --ranlib=emranlib --nm=emnm --extra-cflags="$flags" --extra-ldflags="$flags" \
    --optflags=-Os --disable-autodetect --disable-pthreads --disable-programs --disable-doc --disable-debug \
    --disable-network --disable-avdevice --disable-avfilter --disable-everything --enable-zlib --enable-protocol=file \
    --enable-demuxer=$demuxers --enable-decoder=$decoders --enable-parser=$parsers \
    --enable-bsf=vp9_superframe_split,extract_extradata,h264_mp4toannexb,hevc_mp4toannexb > configure.log
  make -j"$jobs" > make.log 2>&1
  make install > install.log 2>&1
  cd "$libs/openmpt"
  emconfigure "$work/openmpt-0.8.11/configure" --host=wasm32-unknown-emscripten --prefix="$libs" --disable-shared \
    --enable-static --disable-openmpt123 --disable-examples --disable-tests --disable-doxygen-doc --without-mpg123 \
    --without-ogg --without-vorbis --without-vorbisfile --without-portaudio --without-portaudiocpp --without-pulseaudio \
    --without-sndfile --without-flac PKG_CONFIG=false PTHREAD_CFLAGS=' ' ZLIB_CFLAGS=--use-port=zlib ZLIB_LIBS=--use-port=zlib \
    CFLAGS="-Os $flags" CXXFLAGS="-Os $flags -fwasm-exceptions" LDFLAGS="$flags -fwasm-exceptions" > configure.log 2>&1
  emmake make -j"$jobs" > make.log 2>&1
  emmake make install > install.log 2>&1
  embuilder build zlib > "$libs/zlib.log" 2>&1
  sysroot=$(em-config CACHE)/sysroot
  emcmake cmake -S "$work/gme-0.6.6" -B "$libs/gme" -DCMAKE_BUILD_TYPE=MinSizeRel -DCMAKE_INSTALL_PREFIX="$libs" \
    -DGME_BUILD_SHARED=OFF -DGME_BUILD_STATIC=ON -DGME_BUILD_EXAMPLES=OFF -DGME_BUILD_TESTING=OFF -DGME_YM2612_EMU=GENS \
    -DCMAKE_CXX_FLAGS="-fwasm-exceptions -msimd128" -DZLIB_INCLUDE_DIR="$sysroot/include" \
    -DZLIB_LIBRARY="$sysroot/lib/wasm32-emscripten/libz.a" > "$libs/gme/cmake.log" 2>&1
  cmake --build "$libs/gme" -j"$jobs" > "$libs/gme/make.log" 2>&1
  cmake --install "$libs/gme" > "$libs/gme/install.log" 2>&1
  touch "$libs/done"
fi

emcc -c "$out/native/web.c" -o "$libs/web.o" -O3 $flags -fwasm-exceptions -D_GNU_SOURCE -Wno-nullability-completeness \
  -I"$out/native" -I"$mac" -I"$libs/include"
emcc "$libs/web.o" -o "$libs/codecs.js" -Oz $flags -fwasm-exceptions -L"$libs/lib" \
  -lgme -lopenmpt -lavformat -lavcodec -lswscale -lswresample -lavutil -lc++ -lc++abi -lworkerfs.js \
  -sMODULARIZE -sEXPORT_ES6 -sENVIRONMENT=worker -sALLOW_MEMORY_GROWTH -sMAXIMUM_MEMORY=1GB -sSTACK_SIZE=2MB \
  -sEXPORTED_FUNCTIONS=_malloc,_free -sEXPORTED_RUNTIME_METHODS=FS,WORKERFS,HEAPU8,HEAPF32,HEAPF64 \
  -sINCOMING_MODULE_JS_API=instantiateWasm
install -m 644 "$libs/codecs.js" "$libs/codecs.wasm" "$out/"

{
  cat << 'END'
The player opens files that browsers can't with codecs.wasm, built by scripts/codecs.sh from FFmpeg 9.1, libopenmpt 0.8.11,
Game_Music_Emu 0.6.6 and zlib with Emscripten 7.0.5. That script names the source of each one and can rebuild the file, also
with changed versions of these libraries.

instruments.bin holds shortened recordings from the Fluid (R3) General MIDI SoundFont, made by scripts/instruments.ts.


Fluid (R3) General MIDI SoundFont

Copyright (c) 2000-2002, 2008 Frank Wen <getfrank@gmail.com>

Permission is hereby granted, free of charge, to any person
obtaining a copy of this software and associated documentation
files (the "Software"), to deal in the Software without
restriction, including without limitation the rights to use,
copy, modify, merge, publish, distribute, sublicense, and/or sell
copies of the Software, and to permit persons to whom the
Software is furnished to do so, subject to the following
conditions:

The above copyright notice and this permission notice shall be
included in all copies or substantial portions of the Software.

THE SOFTWARE IS PROVIDED "AS IS", WITHOUT WARRANTY OF ANY KIND,
EXPRESS OR IMPLIED, INCLUDING BUT NOT LIMITED TO THE WARRANTIES
OF MERCHANTABILITY, FITNESS FOR A PARTICULAR PURPOSE AND
NONINFRINGEMENT. IN NO EVENT SHALL THE AUTHORS OR COPYRIGHT
HOLDERS BE LIABLE FOR ANY CLAIM, DAMAGES OR OTHER LIABILITY,
WHETHER IN AN ACTION OF CONTRACT, TORT OR OTHERWISE, ARISING
FROM, OUT OF OR IN CONNECTION WITH THE SOFTWARE OR THE USE OR
OTHER DEALINGS IN THE SOFTWARE.
END
  emscripten=$work/emsdk-7.0.5/upstream/emscripten
  while read -r name file; do
    printf '\n\n%s\n\n' "$name"
    cat "$file"
  done << END
openmpt-0.8.11/LICENSE $work/openmpt-0.8.11/LICENSE
gme-0.6.6/license.txt $work/gme-0.6.6/license.txt
ffmpeg-9.1/COPYING.LGPLv2.1 $work/ffmpeg-9.1/COPYING.LGPLv2.1
zlib/LICENSE $(find "$emscripten/cache/ports/zlib" -name LICENSE | head -1)
emscripten/LICENSE $emscripten/LICENSE
musl/COPYRIGHT $emscripten/system/lib/libc/musl/COPYRIGHT
libcxx/LICENSE.TXT $emscripten/system/lib/libcxx/LICENSE.TXT
END
} > "$out/LICENSES.txt"
