#!/usr/bin/env bash
# E1-6: the tables of euler1d/solver/src/main.rt are the values of CFD_Lean at the pin.
# Builds fv1d in the pinned copy, runs cases/euler-density-wave.json, and compares the six tables
# with the snapshots of step 0 and step 95, bit for bit. Also compares the bit patterns in
# euler1d/solver/specs/Lib.antt, and checks that step 95 is the last step, at the end time.
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
REPO_ROOT="$(cd "$SCRIPT_DIR/.." && pwd)"
cd "$REPO_ROOT"

unset JAVA_HOME
source "$SCRIPT_DIR/env.sh"
source "$SCRIPT_DIR/env_lean.sh"
source "$SCRIPT_DIR/phase0a_guard.sh"

PIN="ae3143357c1dcd554c7ce694e6f582c64d1b3b1d"
CO="$TOOLCHAIN_DIR/cfd_lean_route_b"
phase0a_guard "$CO"

[ "$(git -C "$CO" rev-parse HEAD)" = "$PIN" ] || { echo "ERROR: $CO is not at $PIN" >&2; exit 1; }
[ -z "$(git -C "$CO" status --porcelain)" ] || { echo "ERROR: $CO is not clean" >&2; exit 1; }

LEAN_PREFIX="$(realpath "$(cd "$CO" && lean --print-prefix)")"
case "$LEAN_PREFIX" in
  "$(realpath "$TOOLCHAIN_DIR/elan")"/*) ;;
  *) echo "ERROR: lean ($LEAN_PREFIX) is outside $TOOLCHAIN_DIR/elan" >&2; exit 1 ;;
esac

T0="$(date +%s)"
(cd "$CO" && lake build fv1d) | tail -n 1
echo "METRIC[fv1d_lake_build]: elapsed=$(($(date +%s) - T0))s"

OUT="$(mktemp -d "$TOOLCHAIN_DIR/tmp/e1_6.XXXXXX")"
trap 'rm -rf "$OUT"' EXIT
(cd "$CO" && .lake/build/bin/fv1d --case cases/euler-density-wave.json --output "$OUT/run" --snapshot-every 1)

python3 -I - "$OUT/run" euler1d/solver/src/main.rt euler1d/solver/specs/Lib.antt <<'PY'
import csv, json, re, struct, sys
from pathlib import Path

run, main, specs = Path(sys.argv[1]), Path(sys.argv[2]).read_text("utf-8"), Path(sys.argv[3]).read_text("utf-8")
snaps = run / "snapshots"
info = json.loads((run / "run.json").read_text("utf-8"))
if info["steps"] != 95 or info["final_time"] != 0.125:
    raise SystemExit("ERROR: fv1d did not end at step 95 and time 0.125")
files = sorted(p.name for p in snaps.glob("*.csv"))
if files != [f"solution_{k:06d}.csv" for k in range(96)]:
    raise SystemExit(f"ERROR: expected the snapshots of steps 0 to 95, got {len(files)}")
names = {"r": "density", "m": "x_momentum_density", "e": "total_energy_density"}
for table, step in (("initial", 0), ("reference", 95)):
    rows = list(csv.DictReader((snaps / f"solution_{step:06d}.csv").open()))
    for short, column in names.items():
        found = re.findall(rf"pub fn {table}_{short}\(\) -> \[f64; 80\]\s*ensures \{{ result ≡ specs\.{table}_{short} \}}\s*\{{\s*\[(.*?)\]\s*\}}", main, re.S)
        if len(found) != 1:
            raise SystemExit(f"ERROR: expected one table {table}_{short}")
        mine = [float(x).hex() for x in found[0].replace("\n", " ").split(",") if x.strip()]
        lean = [float(row[column]).hex() for row in rows]
        if len(mine) != 80 or mine != lean:
            raise SystemExit(f"ERROR: {table}_{short} differs from CFD_Lean")
        found = re.findall(rf"^{table}_{short} =\n(.*?\])$", specs, re.S | re.M)
        if len(found) != 1:
            raise SystemExit(f"ERROR: expected one table {table}_{short} in specs/Lib.antt")
        bits = [int(x) for x in re.findall(r"Bits\.of_bits binary64 (\d+)", found[0])]
        if bits != [struct.unpack("<Q", struct.pack("<d", float(row[column])))[0] for row in rows]:
            raise SystemExit(f"ERROR: {table}_{short} in specs/Lib.antt differs from CFD_Lean")
print("TABLES_EQUAL_CFD_LEAN=PASS (6 tables, 480 values, steps 0 and 95)")
PY
echo "E1_6_TABLES_STATUS=PASS"
