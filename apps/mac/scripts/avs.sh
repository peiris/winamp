#!/bin/bash
# Build .build/avs/libavs.dylib from Winamp's Advanced Visualization Studio. The first run takes a few minutes.
set -euo pipefail
cd "$(dirname "$0")/.."
work=$PWD/.build/avs
# The grandchild/vis_avs fork of AVS 2.81d does not build for macOS. MacAmp keeps a copy of its commit 1cee1f3d that does.
commit=198b55092c11c6ebb006d905eea91396f43fafbe
source=$work/avs-${commit:0:8}
library=$work/libavs.dylib
mkdir -p "$work"

if [ ! -d "$source" ]; then
  file=$work/avs.tar
  curl -fsSL -o "$file" "https://github.com/alexrel/macamp/archive/$commit.tar.gz"
  echo "56678134589b9d78a48669ba535d51814478496e7ad7b84018979183af390a48  $file" | shasum -a 256 -c - > /dev/null
  mkdir -p "$source.part"
  tar -xf "$file" -C "$source.part" --strip-components 4 "macamp-$commit/MacAmp/Vendor/AVS"
  tar -xOf "$file" "macamp-$commit/LICENSE" > "$source.part/MacAmp-LICENSE.txt"
  mv "$source.part" "$source"
  rm "$file"
fi

[ -f "$library" ] && [ "$library" -nt scripts/avs.sh ] && exit 0

# NO_MMX picks the C code over the old MMX assembly. EEL_TARGET_PORTABLE interprets preset code, so no executable memory.
flags=(-O2 -fvisibility=hidden -w -mmacosx-version-min=14.0 -DNO_MMX -DNO_FFMPEG -D_USE_MATH_DEFINES -DWFMO
  -DEEL_TARGET_PORTABLE -DSIMD_MODE_X86_SSE)
for arch in arm64 x86_64; do
  out=$work/$arch
  rm -rf "$out"
  mkdir -p "$out"
  if [ "$arch" = arm64 ]; then
    target=(-arch arm64 -I"$source/compat/arm64")
  else
    target=(-arch x86_64 -mssse3)
  fi
  (
    cd "$source/avs"
    export out
    printf '%s\n' vis_avs/*.cpp uuid.cpp 3rdparty/md_fft.cpp 3rdparty/pevents.cpp | xargs -P 4 -I{} /bin/bash -c \
      'clang++ -std=c++14 "$@" -c "{}" -o "$out/$(echo "{}" | tr / _).o"' _ "${flags[@]}" "${target[@]}"
    printf '%s\n' platform.c platform_macos.c 3rdparty/WDL-EEL2/eel2/nseel-*.c | xargs -P 4 -I{} /bin/bash -c \
      'clang -std=gnu11 "$@" -c "{}" -o "$out/$(echo "{}" | tr / _).o"' _ "${flags[@]}" "${target[@]}"
  ) > "$out.log" 2>&1
  clang++ -arch "$arch" -mmacosx-version-min=14.0 -dynamiclib -install_name @rpath/libavs.dylib -Wl,-dead_strip \
    "$out"/*.o -o "$out/libavs.dylib"
done

lipo -create "$work/arm64/libavs.dylib" "$work/x86_64/libavs.dylib" -output "$library.part"
strip -x "$library.part"
codesign --force --sign - "$library.part"
rm -rf "$work/include"
mkdir -p "$work/include"
cp "$source/avs/vis_avs/avs.h" "$source/avs/vis_avs/avs_editor.h" "$work/include/"
for notice in AVS-LICENSE.txt MacAmp-LICENSE.txt avs/3rdparty/WDL-EEL2/LICENSE.txt compat/arm64/SSE2NEON-LICENSE.txt \
  avs/3rdparty/LICENSE.json.txt avs/3rdparty/LICENSE.pevents.txt avs/3rdparty/LICENSE.stb_image.txt; do
  echo "==== $notice ===="
  cat "$source/$notice"
  echo
done > "$work/LICENSE.txt"
mv "$library.part" "$library"
