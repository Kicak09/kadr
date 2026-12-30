#!/bin/bash
# Builds the small FFmpeg that reads what the window cannot (HEVC without a driver, ProRes, AC-3) and writes HEVC and ProRes.
# Everything in it is under the LGPL 2.1 or a freer licence: no --enable-gpl, no x264, no x265.
#   bash ffmpeg.sh win|linux <folder for the work> → <folder>/<system>/ffmpeg[.exe]
set -euo pipefail
system=$1; mkdir -p "$2"; work=$(cd "$2" && pwd); place=$work/$system; sources=$work/sources
archive=http://archive.ubuntu.com/ubuntu/pool/universe
mkdir -p "$sources" "$place/build/ffmpeg"
bring() { # name, address, sha256
  [ -d "$sources/$1" ] && return
  curl -fsSL --retry 5 -o "$sources/$1.tar" "$2"
  echo "$3  $sources/$1.tar" | sha256sum -c --quiet
  mkdir -p "$sources/$1.new"; tar -xf "$sources/$1.tar" -C "$sources/$1.new" --strip-components 1
  mv "$sources/$1.new" "$sources/$1"
}
bring ffmpeg $archive/f/ffmpeg/ffmpeg_8.0.1.orig.tar.xz 05ee0b03119b45c0bdb4df654b96802e909e0a752f72e4fe3794f487229e5a41
bring kvazaar $archive/k/kvazaar/kvazaar_2.3.2.orig.tar.gz b95d2e20f2b0d8d7ed320055740be2e7a730abe28b153b5a788cfca371cc38b2
bring svt-av1 $archive/s/svt-av1/svt-av1_2.3.0+dfsg.orig.tar.xz 815e88cc539c41b8ebd1a6f362f82ab510147635fc6c3edfa35edcfbed302cd8
options=(-DCMAKE_BUILD_TYPE=Release -DBUILD_SHARED_LIBS=OFF -DCMAKE_INSTALL_PREFIX="$place/libraries" -DCMAKE_INSTALL_LIBDIR=lib)
target=(); encoders=libsvtav1,libkvazaar,prores_ks,mjpeg,aac,pcm_s16le,pcm_s24le,pcm_f32le,rawvideo; name=ffmpeg; static=
if [ "$system" = win ]; then
  cat > "$place/windows.cmake" <<X
set(CMAKE_SYSTEM_NAME Windows)
set(CMAKE_SYSTEM_PROCESSOR AMD64)
set(CMAKE_C_COMPILER x86_64-w64-mingw32-gcc-posix)
set(CMAKE_CXX_COMPILER x86_64-w64-mingw32-g++-posix)
set(CMAKE_RC_COMPILER x86_64-w64-mingw32-windres)
set(CMAKE_FIND_ROOT_PATH_MODE_PROGRAM NEVER)
X
  options+=(-DCMAKE_TOOLCHAIN_FILE="$place/windows.cmake")
  target=(--cross-prefix=x86_64-w64-mingw32- --cc=x86_64-w64-mingw32-gcc-posix --cxx=x86_64-w64-mingw32-g++-posix --arch=x86_64 --target-os=mingw32)
  name=ffmpeg.exe; static=-DKVZ_STATIC_LIB
fi
if [ ! -f "$place/libraries/lib/pkgconfig/kvazaar.pc" ]; then
  cmake -S "$sources/svt-av1" -B "$place/build/svt-av1" "${options[@]}" -DBUILD_APPS=OFF -DBUILD_DEC=OFF
  cmake --build "$place/build/svt-av1" -j"$(nproc)" --target install
  cmake -S "$sources/kvazaar" -B "$place/build/kvazaar" "${options[@]}" -DBUILD_TESTS=OFF -DBUILD_KVAZAAR_BINARY=OFF
  cmake --build "$place/build/kvazaar" -j"$(nproc)" --target install
fi
cd "$place/build/ffmpeg"
PKG_CONFIG_PATH=$place/libraries/lib/pkgconfig PKG_CONFIG_LIBDIR=$place/libraries/lib/pkgconfig "$sources/ffmpeg/configure" "${target[@]}" \
  --pkg-config=pkg-config --pkg-config-flags=--static --enable-static --disable-shared --disable-autodetect --disable-everything --disable-doc --disable-debug --disable-ffplay --disable-ffprobe --disable-network --disable-avdevice \
  --enable-libsvtav1 --enable-libkvazaar --enable-protocol=file,pipe --enable-demuxer=mov,matroska,avi,mpegts,mpegps,mxf,wav,rawvideo,pcm_f32le,hevc,ogg,image_tiff_pipe \
  --enable-muxer=mov,mp4,null,rawvideo,pcm_f32le,image2,image2pipe,hevc \
  --enable-decoder=hevc,h264,prores,dnxhd,cfhd,dvvideo,mjpeg,mpeg4,mpeg2video,mpeg1video,vp9,av1,aac,ac3,eac3,dca,alac,mp2,mp3,opus,vorbis,flac,pcm_s16le,pcm_s16be,pcm_s24le,pcm_s24be,pcm_s32le,pcm_s32be,pcm_f32le,pcm_f32be,pcm_u8,pcm_bluray,pcm_dvd,rawvideo,tiff \
  --enable-parser=hevc,h264,aac,ac3,dca,mjpeg,mpegaudio,mpegvideo,vp9,av1,mpeg4video,opus,flac --enable-bsf=hevc_mp4toannexb,h264_mp4toannexb,extract_extradata,aac_adtstoasc,av1_frame_merge \
  --enable-encoder=$encoders --enable-filter=scale,format,aresample,aformat,null,anull,copy,transpose,hflip,vflip,rotate,setparams,setsar,crop,yadif,xstack,tile \
  --extra-cflags="-I$place/libraries/include $static" --extra-ldflags="-L$place/libraries/lib -static" --extra-libs="-lstdc++ -lm -lpthread" > configure.txt
make -j"$(nproc)" "$name" > make.txt 2>&1 || { tail -30 make.txt; exit 1; }
[ "$system" = win ] && x86_64-w64-mingw32-strip -o "$place/$name" "$name" || strip -o "$place/$name" "$name"
grep '^License' configure.txt
# Their licences travel with the program, and the sources lie beside the installer.
mkdir -p "$place/licencje"
cp "$sources/ffmpeg/COPYING.LGPLv2.1" "$place/licencje/FFmpeg.txt"; cp "$sources/kvazaar/LICENSE" "$place/licencje/Kvazaar.txt"
cat "$sources/svt-av1/LICENSE.md" "$sources/svt-av1/PATENTS.md" > "$place/licencje/SVT-AV1.txt"
ls -l "$place/$name"
