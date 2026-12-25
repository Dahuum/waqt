"""Check PNG dimensions and catch duplicate screenshots before store upload."""
from pathlib import Path
import hashlib
import struct
import sys
import subprocess

folder = Path(sys.argv[1]) if len(sys.argv) > 1 else Path("AppStore/screenshots")
raw_device = sys.argv[2] if len(sys.argv) > 2 else None
gallery_only = len(sys.argv) > 3 and sys.argv[3] == "true"
assert raw_device in (None, "iPhone", "iPad"), "Unknown simulator family"
for device, sizes in {
    "iPhone": {(1320, 2868), (1290, 2796), (1284, 2778), (1242, 2688)},
    "iPad": {(2064, 2752), (2048, 2732)},
}.items():
    if raw_device and device != raw_device:
        continue
    shots = sorted(folder.glob(device + "-*.png"))
    assert (len(shots) == (2 if gallery_only else 9) if raw_device else 1 <= len(shots) <= 10), f"Check number of screenshots for {device}"
    seen = set()
    for path in shots:
        subprocess.run([sys.executable, str(Path(__file__).with_name("check-capture.py")), str(path)], check=True)
        data = path.read_bytes()
        assert data.startswith(b"\x89PNG\r\n\x1a\n"), path
        size = struct.unpack(">II", data[16:24])
        assert size in sizes, (path, size)
        if not raw_device:
            assert data[24:26] == bytes([8, 2]), f"Expected 8-bit RGB without alpha in {path}"
            assert b"tRNS" not in data[:data.index(b"IDAT")], f"Transparency in {path}"
        digest = hashlib.sha256(data).digest()
        assert digest not in seen, f"Duplicate screenshot {path}"
        seen.add(digest)
        print(path.name, *size)
