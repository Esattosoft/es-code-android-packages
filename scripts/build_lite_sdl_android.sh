#!/usr/bin/env bash
set -euo pipefail

source_dir="$(realpath "$1")"
output_dir="$(realpath -m "$2")"
ttf_source="$(realpath "$3")"
ndk="$ANDROID_HOME/ndk/27.2.12479018"
cmake="$ANDROID_HOME/cmake/3.22.1/bin/cmake"
ninja="$ANDROID_HOME/cmake/3.22.1/bin/ninja"
readelf="$ndk/toolchains/llvm/prebuilt/linux-x86_64/bin/llvm-readelf"

test "$(git -C "$source_dir" rev-parse HEAD)" = "5d249570393f7a37e037abf22cd6012a4cc56a71"
for abi in arm64-v8a x86_64; do
    build_dir="$output_dir/$abi/build"
    prefix="$output_dir/$abi/install"
    "$cmake" -S "$source_dir" -B "$build_dir" -G Ninja \
        -DCMAKE_MAKE_PROGRAM="$ninja" \
        -DCMAKE_TOOLCHAIN_FILE="$ndk/build/cmake/android.toolchain.cmake" \
        -DANDROID_ABI="$abi" -DANDROID_PLATFORM=26 \
        -DANDROID_SUPPORT_FLEXIBLE_PAGE_SIZES=ON \
        -DCMAKE_BUILD_TYPE=Release -DCMAKE_INSTALL_PREFIX="$prefix" \
        -DSDL_SHARED=ON -DSDL_STATIC=OFF -DSDL_TEST=OFF
    "$cmake" --build "$build_dir" --parallel 2
    "$cmake" --install "$build_dir"

    "$cmake" -S "$ttf_source" -B "$output_dir/$abi/ttf" -G Ninja \
        -DCMAKE_MAKE_PROGRAM="$ninja" \
        -DCMAKE_TOOLCHAIN_FILE="$ndk/build/cmake/android.toolchain.cmake" \
        -DANDROID_ABI="$abi" -DANDROID_PLATFORM=26 \
        -DANDROID_SUPPORT_FLEXIBLE_PAGE_SIZES=ON \
        -DCMAKE_BUILD_TYPE=Release -DCMAKE_INSTALL_PREFIX="$prefix" \
        -DSDL2_DIR="$prefix/lib/cmake/SDL2" -DSDL2_LIBRARY="$prefix/lib/libSDL2.so" \
        -DSDL2_INCLUDE_DIR="$prefix/include/SDL2" -DBUILD_SHARED_LIBS=ON \
        -DSDL2TTF_VENDORED=ON -DSDL2TTF_HARFBUZZ=OFF \
        -DSDL2TTF_SAMPLES=OFF -DSDL2TTF_INSTALL=ON
    "$cmake" --build "$output_dir/$abi/ttf" --parallel 2
    "$cmake" --install "$output_dir/$abi/ttf"
    test -f "$prefix/lib/libSDL2_ttf.so"

    library="$(find "$prefix" -type f -name 'libSDL2.so*' -print -quit)"
    test -n "$library"
    test -f "$prefix/include/SDL2/SDL.h"
    case "$abi" in
        arm64-v8a) machine='AArch64' ;;
        x86_64) machine='Advanced Micro Devices X86-64' ;;
    esac
    "$readelf" -h "$library" | grep -F "$machine"
    "$readelf" --dyn-syms --wide "$library" | grep -E '[[:space:]]SDL_CreateWindow$'
done
