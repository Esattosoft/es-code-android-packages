#!/usr/bin/env bash
set -euo pipefail
pygame="$(realpath "$1")"
cpython="$(realpath "$2")"
sdl="$(realpath "$3")"
output="$(realpath -m "$4")"
ndk="$ANDROID_HOME/ndk/27.2.12479018/toolchains/llvm/prebuilt/linux-x86_64/bin"
host_python="$(command -v python)"
native_runtime="$(realpath app/build/intermediates/merged_native_libs/debug)"

for abi in arm64-v8a x86_64; do
    case "$abi" in
        arm64-v8a) target=aarch64-linux-android; machine=AArch64 ;;
        x86_64) target=x86_64-linux-android; machine='Advanced Micro Devices X86-64' ;;
    esac

    build="$output/$abi"
    prefix="$sdl/$abi/install"
    mkdir -p "$build/python-config" "$build/source"
    cp -a "$pygame/." "$build/source/"
    unset CFLAGS LDFLAGS LDSHARED
    export CC="$ndk/${target}26-clang" CXX="$ndk/${target}26-clang++"
    export AR="$ndk/llvm-ar" RANLIB="$ndk/llvm-ranlib"
    (
        cd "$build/python-config"
        "$cpython/configure" --build="$("$cpython/config.guess")" \
            --host="$target" --with-build-python="$host_python" \
            --without-ensurepip --enable-shared > configure.log 2>&1 ||
            { tail -80 configure.log; exit 1; }
    )

    cd "$build/source"
    # Build the Pygame core and its SDL_ttf font extension.
    "$host_python" - <<'PY_SETUP'
from pathlib import Path
source = Path("buildconfig/Setup.SDL2.in").read_text()
core = source.split("#these modules are required", 1)[1].splitlines()[2:]
font = next(line for line in source.splitlines() if line.startswith("font "))
optional = "FONT = -lSDL2_ttf\n" + font + "\n"
# Fixed-size software windows keep their logical coordinates while SDL fits
# them to the portrait preview. Preserve custom GL, full-screen and resize modes.
display = Path("src_c/display.c")
code = display.read_text()
start = "    if (!SDL_WasInit(SDL_INIT_VIDEO)) {"
fit = """    int fit_preview = w > 0 && h > 0 &&
        !(flags & (PGS_OPENGL | PGS_FULLSCREEN | PGS_RESIZABLE));
    if (fit_preview)
        flags |= PGS_SCALED;

"""
mode_start = code.index("pg_set_mode(PyObject *self")
point = code.index(start, mode_start)
code = code[:point] + fit + code[point:]
integer_scale = "                        !(flags & PGS_FULLSCREEN ||"
if code.count(integer_scale) != 1:
    raise SystemExit("Pygame's SDL scaling code has changed")
code = code.replace(integer_scale, "                        !fit_preview && !(flags & PGS_FULLSCREEN ||")
display.write_text(code)

# Linux's fontconfig utility is unavailable on Android. Publish the standard
# Android families when present and retain Pygame's bundled default otherwise.
sysfont = Path("src_py/sysfont.py")
font_source = sysfont.read_text()
linux_lookup = "        fonts = initsysfonts_unix()"
if font_source.count(linux_lookup) != 1:
    raise SystemExit("Pygame's system font lookup has changed")
android_lookup = """        fonts = {}
        family_files = {
            "roboto": (
                ("Roboto-Regular.ttf", False, False),
                ("Roboto-Bold.ttf", True, False),
                ("Roboto-Italic.ttf", False, True),
                ("Roboto-BoldItalic.ttf", True, True),
            ),
            "monospace": (("DroidSansMono.ttf", False, False),),
            "notoserif": (
                ("NotoSerif-Regular.ttf", False, False),
                ("NotoSerif-Bold.ttf", True, False),
            ),
        }
        for family, files in family_files.items():
            for filename, bold, italic in files:
                path = join("/system/fonts", filename)
                if os.path.isfile(path):
                    _addfont(family, bold, italic, path, fonts)"""
sysfont.write_text(font_source.replace(linux_lookup, android_lookup))

Path("Setup").write_text(
    "SDL = -D_REENTRANT -DSDL2 -lSDL2\nDEBUG =\n" + optional +
    "\n".join(core) + "\n"
)
PY_SETUP
    export CFLAGS="-I$build/python-config -I$cpython/Include -I$prefix/include/SDL2 -fPIC"
    libpython="$(find "$native_runtime" -path "*/$abi/libpython3.13.so" -print -quit)"
    test -f "$libpython"
    export LDFLAGS="-L$prefix/lib -Wl,-z,max-page-size=16384 -Wl,--no-as-needed $libpython -Wl,--as-needed"
    export LDSHARED="$CC -shared"
    export PYGAME_CROSS_COMPILE=TRUE
    "$host_python" setup.py build_py --build-lib "$build/package"
    install -m 644 src_py/freesansbold.ttf "$build/package/pygame/freesansbold.ttf"
    install -m 644 src_py/pygame_icon.bmp "$build/package/pygame/pygame_icon.bmp"
    "$host_python" setup.py build_ext --build-lib "$build/package" --build-temp "$build/objects"

    for module in base display event mouse draw surface time font; do
        library="$(find "$build/package/pygame" -maxdepth 1 -name "$module.*.so" -print -quit)"
        test -n "$library"
        "$ndk/llvm-readelf" -h "$library" | grep -F "$machine"
        "$ndk/llvm-readelf" --dyn-syms --wide "$library" | grep -E "[[:space:]]PyInit_${module}$"
        "$ndk/llvm-readelf" -d "$library" | grep -F "[libpython3.13.so]"
    done
done

for abi in arm64-v8a x86_64; do
    package="$output/$abi/package"
    while IFS= read -r -d '' extension; do
        mv "$extension" "${extension%%.cpython-*}.so"
    done < <(find "$package/pygame" -name '*.cpython-*.so' -print0)
    mkdir -p "$output/assets/pygame" "$output/jniLibs/$abi"
    "$host_python" -m zipfile -c "$output/assets/pygame/$abi.zip" "$package/pygame"
    library="$(find "$sdl/$abi/install" -type f -name 'libSDL2.so*' -print -quit)"
    test -n "$library"
    install -m 644 "$library" "$output/jniLibs/$abi/libSDL2.so"
    install -m 644 "$sdl/$abi/install/lib/libSDL2_ttf.so" "$output/jniLibs/$abi/libSDL2_ttf.so"
    install -m 644 "$pygame/docs/LGPL.txt" "$output/assets/pygame/LICENSE-Pygame.txt"
    install -m 644 "$sdl/../upstream-sdl/LICENSE.txt" "$output/assets/pygame/LICENSE-SDL.txt"
    install -m 644 "$sdl/../upstream-sdl-ttf/LICENSE.txt" "$output/assets/pygame/LICENSE-SDL-ttf.txt"
    install -m 644 "$sdl/../upstream-sdl-ttf/external/freetype/docs/FTL.TXT" "$output/assets/pygame/LICENSE-FreeType.txt"
done
