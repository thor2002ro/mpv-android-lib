#!/bin/bash -e

. ../../include/path.sh

if [ "$1" == "build" ]; then
	true
elif [ "$1" == "clean" ]; then
	rm -rf _build$ndk_suffix
	exit 0
else
	exit 255
fi

mkdir -p _build$ndk_suffix
cd _build$ndk_suffix

# FF_VERSION is the upstream override used by av_version_info().
ffmpeg_upstream="$(git -C .. rev-parse '@{upstream}')"
ffmpeg_revision="$(git -C .. symbolic-ref --short HEAD)-$(git -C .. log -1 --format='git-%cs-%h' --abbrev=12 "$ffmpeg_upstream")"
if ! git -C .. diff --quiet "$ffmpeg_upstream" -- ||
    [[ -n "$(git -C .. ls-files --others --exclude-standard -- ':(exclude)FF_VERSION' ':(exclude)_build*/**')" ]]; then
    ffmpeg_revision+=-dirty
fi
printf '%s\n' "$ffmpeg_revision" > ../FF_VERSION

cpu=armv7-a
[[ "$ndk_triple" == "aarch64"* ]] && cpu=armv8-a
[[ "$ndk_triple" == "x86_64"* ]] && cpu=generic
[[ "$ndk_triple" == "i686"* ]] && cpu="i686 --disable-asm"

cpuflags=
[[ "$ndk_triple" == "arm"* ]] && cpuflags="$cpuflags -mfpu=neon -mcpu=cortex-a8"

architecture_args=()
[[ "$ndk_triple" == "arm"* || "$ndk_triple" == "aarch64"* ]] && architecture_args+=(--enable-neon)
[[ "$ndk_triple" == "arm"* ]] && architecture_args+=(--enable-thumb)
if [[ "$ndk_triple" == "aarch64"* || "$ndk_triple" == "arm"* ]]; then
	architecture_args+=(--enable-llvm --enable-unstable --llvm-config="$prefix_dir/bin/llvm-config")
fi

args=(
	--target-os=android --enable-cross-compile
	--cross-prefix=$ndk_triple- --cc=$CC --cxx=$CXX --host-cc=clang --pkg-config=pkg-config --pkg-config-flags=--static --nm=llvm-nm
	--arch=${ndk_triple%%-*} --cpu=$cpu
	--extra-cflags="-I$prefix_dir/include $cpuflags" --extra-ldflags="-L$prefix_dir/lib"
	--optflags=-O3 --enable-lto
	"${architecture_args[@]}"

	--enable-{jni,mediacodec,libtls,libdav1d,libxml2} --disable-vulkan
	--disable-static --enable-shared --enable-{gpl,version3,nonfree}

	# disable unneeded parts
	--disable-{stripping,doc,programs}
	# to keep the build lean we disable some feature quite aggressively:
	# - devices: no practical use on Android
	--disable-{encoders,devices}
	# Screenshots and on-device Dolby Digital / Dolby Digital Plus conversion.
	--enable-encoder=mjpeg,png,ac3,eac3
)
../configure "${args[@]}"

make -j$cores
make DESTDIR="$prefix_dir" install
