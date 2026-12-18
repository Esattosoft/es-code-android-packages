"""Package the Android graphics runtime and verify its expected layout."""
from pathlib import Path
from zipfile import ZIP_DEFLATED, ZipFile

native = Path("build/lite-pygame")
output = Path("dist")
output.mkdir(exist_ok=True)

for abi in ("arm64-v8a", "x86_64"):
    package = output / f"graphics-{abi}.zip"
    with ZipFile(native / f"assets/pygame/{abi}.zip") as src, ZipFile(package, "w", ZIP_DEFLATED) as dst:
        for member in src.infolist():
            if not member.is_dir():
                dst.writestr(member.filename, src.read(member))
        for library in sorted((native / f"jniLibs/{abi}").glob("*.so")):
            dst.write(library, f"lib/{library.name}")
        for license_file in sorted((native / "assets/pygame").glob("LICENSE*")):
            dst.write(license_file, f"licenses/{license_file.name}")

    with ZipFile(package) as archive:
        expected = {
            "pygame/__init__.py",
            "pygame/display.so",
            "pygame/font.so",
            "pygame/freesansbold.ttf",
            "lib/libSDL2.so",
            "lib/libSDL2_ttf.so",
            "licenses/LICENSE-Pygame.txt",
        }
        missing = expected.difference(archive.namelist())
        if missing or archive.testzip():
            raise RuntimeError(f"Invalid {package.name}; missing entries: {sorted(missing)}")
