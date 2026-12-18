"""Fetch the pinned Android NumPy wheels and verify their PyPI SHA-256."""
import hashlib
import json
from pathlib import Path
from urllib.parse import urlsplit
from urllib.request import urlopen
from zipfile import ZipFile

VERSION = "2.6.0rc1"
output = Path("dist")
output.mkdir(exist_ok=True)
with urlopen(f"https://pypi.org/pypi/numpy/{VERSION}/json", timeout=60) as response:
    files = {entry["filename"]: entry for entry in json.load(response)["urls"]}

for abi in ("arm64-v8a", "x86_64"):
    name = f"numpy-{VERSION}-cp313-cp313-android_24_{abi.replace('-', '_')}.whl"
    entry = files[name]
    with urlopen(entry["url"], timeout=120) as response:
        address = urlsplit(response.geturl())
        if address.scheme != "https" or address.hostname != "files.pythonhosted.org":
            raise ValueError("Unexpected NumPy wheel host")
        data = response.read(entry["size"] + 1)
    if len(data) != entry["size"] or hashlib.sha256(data).hexdigest() != entry["digests"]["sha256"]:
        raise ValueError(f"Wheel size or checksum mismatch: {name}")
    package = output / f"numpy-{abi}.zip"
    package.write_bytes(data)
    with ZipFile(package) as archive:
        names = archive.namelist()
        if archive.testzip() or "numpy/__init__.py" not in names:
            raise ValueError(f"Invalid NumPy archive: {name}")
        if not any(member.endswith(".dist-info/licenses/LICENSE.txt") for member in names):
            raise ValueError(f"NumPy license missing from wheel: {name}")
