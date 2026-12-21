"""Build the portable editor formatter ZIP from pinned upstream packages."""
import hashlib
import json
from io import BytesIO
from pathlib import Path, PurePosixPath
from urllib.parse import urlsplit
from urllib.request import urlopen
from zipfile import ZipFile, ZIP_DEFLATED

dist = Path("dist")
dist.mkdir(exist_ok=True)
with ZipFile(dist / "formatter.zip", "w", ZIP_DEFLATED) as out:
    assets = Path("build/editor-tools/editor-formatters")
    assert (assets / "prettier.js").is_file()
    for asset in sorted(assets.iterdir()):
        out.write(asset, "editor-formatters/" + asset.name)
    for package, version in (("autopep8", "2.3.2"), ("pycodestyle", "2.14.0")):
        with urlopen(f"https://pypi.org/pypi/{package}/{version}/json", timeout=45) as response:
            entries = json.load(response)["urls"]
        entry = next(item for item in entries if item["filename"].endswith("-none-any.whl") and "py3" in item["filename"].split("-")[-3].split("."))
        with urlopen(entry["url"], timeout=45) as response:
            origin = urlsplit(response.geturl())
            if origin.scheme != "https" or origin.hostname != "files.pythonhosted.org":
                raise ValueError("Unexpected wheel host")
            data = response.read(entry["size"] + 1)
        if len(data) != entry["size"] or hashlib.sha256(data).hexdigest() != entry["digests"]["sha256"]:
            raise ValueError("Wheel checksum mismatch")
        with ZipFile(BytesIO(data)) as wheel:
            for member in wheel.infolist():
                path = PurePosixPath(member.filename)
                if member.is_dir() or path.is_absolute() or ".." in path.parts:
                    continue
                if member.filename == package + ".py" or path.parts[0].endswith(".dist-info"):
                    out.writestr("python/" + member.filename, wheel.read(member))
