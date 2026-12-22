"""Check PNG dimensions and catch duplicate screenshots before store upload."""
from pathlib import Path
import hashlib
import struct
import sys

folder = Path(sys.argv[1]) if len(sys.argv) > 1 else Path("AppStore/screenshots")
for device, sizes in {
    "iPhone": {(1320, 2868), (1290, 2796), (1284, 2778), (1242, 2688)},
    "iPad": {(2064, 2752), (2048, 2732)},
}.items():
    if len(sys.argv) > 2 and device != sys.argv[2]:
        continue
    shots = sorted(folder.glob(device + "-*.png"))
    assert (len(shots) == 5 if len(sys.argv) > 2 else 1 <= len(shots) <= 10), f"Check number of screenshots for {device}"
    seen = set()
    for path in shots:
        data = path.read_bytes()
        assert data.startswith(b"\x89PNG\r\n\x1a\n"), path
        size = struct.unpack(">II", data[16:24])
        assert size in sizes, (path, size)
        digest = hashlib.sha256(data).digest()
        assert digest not in seen, f"Duplicate screenshot {path}"
        seen.add(digest)
        print(path.name, *size)
