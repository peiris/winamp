#!/bin/bash
# Build .build/projectm/libprojectm.dylib from projectM, the MilkDrop preset engine. The first run takes a few minutes.
set -euo pipefail
cd "$(dirname "$0")/.."
work=$PWD/.build/projectm
version=4.1.8
source=$work/projectm-$version
library=$work/libprojectm.dylib
mkdir -p "$work"

if [ ! -d "$source" ]; then
  file=$work/projectm-$version.tar
  curl -fsSL -o "$file" "https://github.com/projectM-visualizer/projectm/releases/download/v$version/libprojectM-$version.tar.gz"
  echo "f72135e8b8e5fd807f908537255b41ac7ba4830309265e830cb756535487239e  $file" | shasum -a 256 -c - > /dev/null
  mkdir -p "$source.part"
  tar -xf "$file" -C "$source.part" --strip-components 1
  # Apple's OpenGL waits for the GPU to finish with the last frame's buffer on glBufferSubData. A new glBufferData does not.
  perl -pi -e 's/glBufferSubData\((GL_[A-Z_]+), 0, (.+)\);/glBufferData($1, $2, GL_STREAM_DRAW);/' \
    "$source.part"/src/libprojectM/MilkdropPreset/*.cpp
  mv "$source.part" "$source"
  rm "$file"
fi

[ -f "$library" ] && [ "$library" -nt scripts/projectm.sh ] && exit 0

for arch in arm64 x86_64; do
  out=$work/$arch
  [ -f "$out/done" ] && [ "$out/done" -nt scripts/projectm.sh ] && continue
  cmake -S "$source" -B "$out/build" -DCMAKE_BUILD_TYPE=Release -DCMAKE_INSTALL_PREFIX="$out" \
    -DCMAKE_OSX_ARCHITECTURES="$arch" -DCMAKE_OSX_DEPLOYMENT_TARGET=14.0 -DBUILD_SHARED_LIBS=ON \
    -DENABLE_SYSTEM_PROJECTM_EVAL=OFF -DENABLE_PLAYLIST=OFF -DENABLE_SDL_UI=OFF -DBUILD_TESTING=OFF > "$out.cmake.log" 2>&1
  cmake --build "$out/build" -j4 > "$out.make.log" 2>&1
  cmake --install "$out/build" > "$out.install.log" 2>&1
  touch "$out/done"
done

lipo -create "$work/arm64/lib/libprojectM-4.4.dylib" "$work/x86_64/lib/libprojectM-4.4.dylib" -output "$library.part"
install_name_tool -id @rpath/libprojectm.dylib "$library.part"
strip -x "$library.part"
codesign --force --sign - "$library.part"
rm -rf "$work/include"
cp -R "$work/arm64/include" "$work/include"
cp "$source/LICENSE.txt" "$work/LICENSE.txt"
mv "$library.part" "$library"
