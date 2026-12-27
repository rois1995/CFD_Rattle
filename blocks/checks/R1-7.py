#!/usr/bin/env python3
# R1-7.py: the tables of blocks/cases are those of blocks1d/whole_burgers and blocks1d/whole_square, as numbers of the code and as bit patterns
# of the specs. The milestone P1-8 compared these with the output of CFD_Lean. Run from the root of the repository with python3 -I.
import re, struct

def code(path):
    return {n: re.sub(r"\s", "", t).strip(",").split(",") for n, t in re.findall(r"pub fn (\w+)\(\) -> \[f64; \d+\]\s*ensures \{[^}]*\}\s*\{\s*\[([^\]]*)\]\s*\}", open(path).read())}

def bits(path):
    return {n: re.sub(r"\s", "", t).strip(",").split(",") for n, t in re.findall(r"pub (\w+) : List Float\n\w+ =\s*floats \[([^\]]*)\]", open(path).read())}

NEW = "blocks/cases"
code_new, bits_new = code(f"{NEW}/src/lib.rt"), bits(f"{NEW}/specs/Lib.antt")
want = {}
for d, names in {"whole_burgers": {}, "whole_square": {"widths": "square_widths", "initial": "square_initial", "last": "square_last"}}.items():
    c, b = code(f"blocks1d/{d}/src/main.rt"), bits(f"blocks1d/{d}/specs/Lib.antt")
    if set(c) != set(b) or not c:
        raise SystemExit(f"ERROR: tables of {d}: {sorted(c)} and {sorted(b)}")
    for n in c:
        want[names.get(n, n)] = (c[n], b[n])
if set(want) != set(code_new) or set(want) != set(bits_new):
    raise SystemExit(f"ERROR: names: {sorted(want)}, {sorted(code_new)}, {sorted(bits_new)}")
for n, (c, b) in want.items():
    if code_new[n] != c or bits_new[n] != b:
        raise SystemExit(f"ERROR: table {n} is not that of blocks1d")
    if [struct.unpack("<Q", struct.pack("<d", float(x)))[0] for x in c] != [int(x) for x in b]:
        raise SystemExit(f"ERROR: table {n}: the numbers and the bit patterns differ")
print(f"CASE_TABLES=PASS ({len(want)} tables: {', '.join(sorted(want))})")
