"""Detect empty simulator launch frames before accepting the PNG.

Check for variation in encoded rows away from the status and navigation bars.
A solid panel has very few distinct rows regardless of PNG filter selection.
This is a smoke test. It cannot judge layout, text or transient notifications.
"""
from pathlib import Path
import struct
import sys
import zlib

def check(path):
    data = path.read_bytes()
    if data[:8] != b"\x89PNG\r\n\x1a\n":
        raise ValueError("Invalid PNG")
    width, height, depth, kind, _, _, interlaced = struct.unpack(">IIBBBBB", data[16:29])
    if depth != 8 or kind not in (2, 6) or interlaced or width > 4096 or height > 4096:
        raise ValueError("Expected an 8-bit RGB or RGBA simulator screenshot")
    stride = 1 + width * (3 if kind == 2 else 4)
    cursor = 8
    segments = []
    while cursor < len(data):
        length = int.from_bytes(data[cursor:cursor+4], "big")
        if data[cursor+4:cursor+8] == b"IDAT":
            segments.append(data[cursor+8:cursor+8+length])
        cursor += length + 12
    decoder = zlib.decompressobj()
    raw = decoder.decompress(b"".join(segments), stride * height + 1)
    if not decoder.eof or len(raw) != stride * height:
        raise ValueError("Invalid screenshot rows")
    sample = range(height // 5, 4 * height // 5, 3)
    rows = {raw[i*stride:(i+1)*stride] for i in sample}
    if len(rows) < 16:
        raise ValueError("Blank or nearly uniform screenshot")

if __name__ == "__main__":
    try:
        check(Path(sys.argv[1]))
    except (ValueError, zlib.error) as error:
        sys.exit(f"{sys.argv[1]} — {error}")
