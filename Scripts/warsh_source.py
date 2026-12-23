"""Read edition metadata from the same source files the app compiles."""
import ast
from hashlib import sha256
from pathlib import Path
import re

root = Path(__file__).resolve().parents[1]
index = (root / "App/MushafIndex.swift").read_text()
raw = (root / "Resources/Warsh.txt").read_bytes()
digest = sha256(raw).hexdigest()
if digest != "5bb6abce9405303381503d469e0acb34a0ca9ff80789799d21adc51972d877f3":
    raise ValueError("Unrecognized Warsh edition")
lines = raw.decode().splitlines()

def array(field):
    return ast.literal_eval(re.search(r"static let " + field + r"[^=]*= (\[.*?\])", index, re.S)[1])

starts, surahs, names = map(array, ["starts", "surahs", "names"])
splits = set(array("splitStarts"))
