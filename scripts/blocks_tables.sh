#!/usr/bin/env bash
# Phase 2A: tables of numbers in blocks/ are the values that fv2d of CFD_Lean writes at the pin.
#   blocks_tables.sh ID
# blocks/checks/ID.tables has one line for each table:  CASE | STEP | COLUMNS | FILE | FUNCTION
# CASE.json is in cases/ of CFD_Lean. If it is not there, it is in blocks/checks/cases/: then the case is ours, and only the numbers
# are from CFD_Lean. The numbers of FUNCTION in blocks/FILE must be, bit for bit, the columns COLUMNS (names with
# commas) of the snapshot of step STEP, cell after cell. A line  CASE | steps | N  says that the run ends at step N.
# The contract of a table is  ensures { result ≡ specs.FUNCTION }  and no other.
set -euo pipefail

ID="${1:?Usage: blocks_tables.sh ID}"
SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
REPO_ROOT="$(cd "$SCRIPT_DIR/.." && pwd)"
cd "$REPO_ROOT"

unset JAVA_HOME
source "$SCRIPT_DIR/env.sh"
source "$SCRIPT_DIR/env_lean.sh"
source "$SCRIPT_DIR/phase0a_guard.sh"

LIST="blocks/checks/$ID.tables"
[ -s "$LIST" ] || { echo "ERROR: no $LIST" >&2; exit 2; }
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

(cd "$CO" && lake build fv2d) | tail -n 1
OUT="$(mktemp -d "$TOOLCHAIN_DIR/tmp/blocks_tables.XXXXXX")"
trap 'rm -rf "$OUT"' EXIT
sed 's/ |.*//' "$LIST" | sort -u | while read -r CASE; do
  FILE="$CO/cases/$CASE.json"
  [ -f "$FILE" ] || { FILE="$REPO_ROOT/blocks/checks/cases/$CASE.json"; echo "OWN_CASE: $CASE (not in cases/ of CFD_Lean)"; }
  [ -f "$FILE" ] || { echo "ERROR: no case $CASE" >&2; exit 1; }
  (cd "$CO" && .lake/build/bin/fv2d --case "$FILE" --output "$OUT/$CASE" --snapshot-every 1)
done
[ -z "$(git -C "$CO" status --porcelain)" ] || { echo "ERROR: $CO changed" >&2; exit 1; }

python3 -I - "$OUT" "$LIST" <<'PY'
import csv, json, re, sys
from pathlib import Path

out, tables, values, ends = Path(sys.argv[1]), 0, 0, set()
rows = [[x.strip() for x in l.split("|")] for l in Path(sys.argv[2]).read_text("utf-8").splitlines() if l.strip()]
for row in rows:
    if len(row) == 3 and row[1] == "steps":
        steps = json.loads((out / row[0] / "run.json").read_text("utf-8"))["steps"]
        if steps != int(row[2]):
            raise SystemExit(f"ERROR: {row[0]} ended at step {steps}")
        ends.add(row[0])
        continue
    case, step, names, file, function = row
    columns = [c.strip() for c in names.split(",")]
    snapshot = out / case / "snapshots" / f"solution_{int(step):06d}.csv"
    lean = [float(r[c]).hex() for r in csv.DictReader(snapshot.open()) for c in columns]
    source = (Path("blocks") / file).read_text("utf-8")
    kind = r"\[f64; (\d+)\]" if len(columns) == 1 else rf"\[\[f64; {len(columns)}\]; (\d+)\]"
    found = re.findall(rf"^pub fn {function}\(\) -> {kind}\s*ensures \{{ result ≡ specs\.{function} \}}\s*\{{\s*\[(.*?)\]\s*\}}", source, re.S | re.M)
    if len(found) != 1:
        raise SystemExit(f"ERROR: expected one table {function} in {file}")
    mine = [float(x).hex() for x in re.sub(r"[\[\]\s]", "", found[0][1]).split(",") if x]
    if not lean or len(mine) != int(found[0][0]) * len(columns) or mine != lean:
        raise SystemExit(f"ERROR: {function} differs from {case}, step {step}")
    tables, values = tables + 1, values + len(mine)
if tables == 0 or ends != {r[0] for r in rows}:
    raise SystemExit("ERROR: no table, or a case without its line `steps`")
print(f"TABLES_EQUAL_CFD_LEAN=PASS ({tables} tables, {values} values)")
PY
echo "BLOCKS_TABLES_STATUS[$ID]=PASS"
