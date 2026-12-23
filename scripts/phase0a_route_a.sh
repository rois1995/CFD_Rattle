#!/usr/bin/env bash
# Phase 0A.2 Route (a) compatibility test:
#   CFD_Lean (pin ae314335) built on Lean 4.35.0 + Mathlib 56a00585 (zero Lean source edits).
#   1) Incremental pre-translated library test via unmodified rattle/antt/mathlib/tools/port/over.sh.
#   2) Separate selective translation baseline via scripts/phase0a_translate.sh.
# Usage: bash scripts/phase0a_route_a.sh --compat
set -euo pipefail

if [ "${1:-}" != "--compat" ]; then
  echo "Usage: $0 --compat" >&2
  exit 2
fi

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
REPO_ROOT="$(cd "$SCRIPT_DIR/.." && pwd)"
cd "$REPO_ROOT"

source "$SCRIPT_DIR/env.sh"
source "$SCRIPT_DIR/env_lean.sh"
source "$SCRIPT_DIR/phase0a_guard.sh"

PIN_CFD_LEAN="ae3143357c1dcd554c7ce694e6f582c64d1b3b1d"
PIN_MATHLIB_435="56a005855ea17e0b0958f73ec801ae140b0a1679"
CFD_LEAN_SRC="/media/rausa/4TB/SU2_Versions/CFD_Lean"
ANTT_DIR="$REPO_ROOT/rattle/antt"
TOP_ML="$ANTT_DIR/mathlib"
CO="$TOOLCHAIN_DIR/cfd_lean_route_a"
WORK_OVER="$TOOLCHAIN_DIR/work_0a2_a_over"
WORK_SEL="$TOOLCHAIN_DIR/work_0a2_a_compat"
SMALL_CO="$TOOLCHAIN_DIR/lean435_small"

GUARD_DIRS=("$CO" "$WORK_OVER" "$WORK_SEL" "$TOOLCHAIN_DIR/translator_copy" "$TOOLCHAIN_DIR/tr-target")
phase0a_guard "${GUARD_DIRS[@]}"

free_bytes() {
  df -B1 --output=avail "$1" | tail -n 1 | tr -dc '0-9'
}

FREE_4TB_START="$(free_bytes /media/rausa/4TB)"
FREE_SSD_START="$(free_bytes /media/rausa/cfdrattle_tc)"

# 1. Prepare detached clone of CFD_Lean at pin ae314335 configured for Lean 4.35.0 + Mathlib 56a00585
if [ ! -d "$CO/.git" ]; then
  git clone --no-checkout "$CFD_LEAN_SRC" "$CO"
  git -C "$CO" checkout --detach "$PIN_CFD_LEAN"
  printf 'leanprover/lean4:v4.35.0\n' > "$CO/lean-toolchain"
  sed -i 's/warningAsError = true/warningAsError = false/' "$CO/lakefile.toml"
  sed -i "s/fc4f59e577feb1a4956671bc04ac18aaaf8cd842/$PIN_MATHLIB_435/" "$CO/lakefile.toml"
  python3 - "$SMALL_CO/lake-manifest.json" "$CO/lake-manifest.json" <<'PY'
import json, sys
from pathlib import Path
small = json.loads(Path(sys.argv[1]).read_text("utf-8"))
orig = json.loads(Path(sys.argv[2]).read_text("utf-8"))
fp2 = [p for p in orig["packages"] if p.get("name") == "fp2_native"]
if not fp2:
    raise SystemExit("ERROR: fp2_native not found in CFD_Lean lake-manifest.json")
small["packages"] = [p for p in small["packages"] if p.get("name") != "fp2_native"] + fp2
Path(sys.argv[2]).write_text(json.dumps(small, indent=1) + "\n", "utf-8")
PY
  mkdir -p "$CO/.lake"
  cp -a "$SMALL_CO/.lake/packages" "$CO/.lake/packages"
fi

# Verify clone HEAD, Lean 4.35.0 inside $ELAN_HOME, and Mathlib 56a00585
ACTUAL_HEAD="$(git -C "$CO" rev-parse HEAD)"
if [ "$ACTUAL_HEAD" != "$PIN_CFD_LEAN" ]; then
  echo "ERROR: $CO HEAD is $ACTUAL_HEAD, expected $PIN_CFD_LEAN" >&2
  exit 1
fi
MATHLIB_HEAD="$(git -C "$CO/.lake/packages/mathlib" rev-parse HEAD)"
if [ "$MATHLIB_HEAD" != "$PIN_MATHLIB_435" ]; then
  echo "ERROR: Route (a) Mathlib HEAD is $MATHLIB_HEAD, expected $PIN_MATHLIB_435" >&2
  exit 1
fi
LEAN_VER="$(cd "$CO" && lean --version)"
case "$LEAN_VER" in
  *"version 4.35.0,"*) ;;
  *) echo "ERROR: unexpected Lean version in $CO: $LEAN_VER" >&2; exit 1 ;;
esac
LEAN_PREFIX="$(cd "$CO" && lean --print-prefix)"
LEAN_PREFIX_REAL="$(realpath "$LEAN_PREFIX")"
ELAN_REAL="$(realpath "$TOOLCHAIN_DIR/elan")"
case "$LEAN_PREFIX_REAL" in
  "$ELAN_REAL"/*) ;;
  *) echo "ERROR: lean --print-prefix ($LEAN_PREFIX_REAL) is outside $ELAN_REAL" >&2; exit 1 ;;
esac

echo "ROUTE_A_INFO: head=$ACTUAL_HEAD mathlib=$MATHLIB_HEAD lean='$LEAN_VER'"

# 2. Build CFDLean.Schemes.Burgers.Rusanov
phase0a_guard "${GUARD_DIRS[@]}"
T0="$(date +%s)"
(cd "$CO" && lake build CFDLean.Schemes.Burgers.Rusanov)
T1="$(date +%s)"
echo "METRIC[route_a_lake_build]: elapsed=$((T1 - T0))s"

# 3. Incremental pre-translated library test via unmodified rattle/antt/mathlib/tools/port/over.sh
phase0a_guard "${GUARD_DIRS[@]}"
rm -rf "$WORK_OVER"
mkdir -p "$WORK_OVER/lean" "$WORK_OVER/logs"
touch "$WORK_OVER/.mathlib-antt"

LEAN_SYSROOT="$LEAN_PREFIX"
LEAN_BIN="$LEAN_SYSROOT/bin/lean"
LEAN_PATH="$WORK_OVER/lean:$CO/.lake/build/lib/lean"
for p in "$CO"/.lake/packages/*/; do
  LEAN_PATH+=":${p}.lake/build/lib/lean"
done
export LEAN_SYSROOT LEAN_PATH LEAN_STACK_SIZE_KB=2000000 TR_THREADS="${JOBS:-2}"
ulimit -s hard || true

(cd "$TOP_ML/tools/translate/lean" && "$LEAN_BIN" -c "$WORK_OVER/lean/Dump.c" Dump.lean && "${LEAN_BIN}c" -O2 -o "$WORK_OVER/lean/dump" "$WORK_OVER/lean/Dump.c" dump.c)
cat > "$WORK_OVER/lean/Final.lean" <<'EOF'
import CFDLean.Schemes.Burgers.Rusanov
EOF
(cd "$WORK_OVER/lean" && "$LEAN_BIN" -E hasSorry -o "$WORK_OVER/lean/Final.olean" Final.lean)

OVER_LOG="$WORK_OVER/logs/over.log"
T0="$(date +%s)"
OVER_RC=0
/usr/bin/time -v bash "$TOP_ML/tools/port/over.sh" "$TOP_ML" "$WORK_OVER" CFDLean.Burgers.Rusanov.consistent > "$OVER_LOG" 2>&1 || OVER_RC=$?
T1="$(date +%s)"
OVER_ELAPSED=$((T1 - T0))
OVER_RSS="$(grep -m1 'Maximum resident set size' "$OVER_LOG" | awk -F: '{gsub(/[^0-9]/,"",$2); print $2}')"
if [ -z "$OVER_RSS" ] || ! [[ "$OVER_RSS" =~ ^[0-9]+$ ]] || [ "$OVER_RSS" -le 0 ]; then
  echo "ERROR: missing or unparseable peak RSS in $OVER_LOG" >&2
  exit 1
fi
OVER_BYTES="$(du -sb "$WORK_OVER" | awk '{print $1}')"
echo "METRIC[route_a_over]: elapsed=${OVER_ELAPSED}s peak_rss_kb=${OVER_RSS} disk_bytes=${OVER_BYTES} rc=${OVER_RC}"

EXPECTED_DIAG="this isn't the Mathlib that the library follows (NOTICE.md has its commit)"
if [ "$OVER_RC" -eq 0 ]; then
  phase0a_guard "${GUARD_DIRS[@]}"
  CHECK_OVER_LOG="$WORK_OVER/logs/check_over.log"
  T0="$(date +%s)"
  CHECK_OVER_RC=0
  /usr/bin/time -v python3 "$TOP_ML/tools/check.py" --over "$WORK_OVER" "$ANTT_DIR" CFDLean.Burgers.Rusanov.consistent > "$CHECK_OVER_LOG" 2>&1 || CHECK_OVER_RC=$?
  T1="$(date +%s)"
  CHECK_OVER_RSS="$(grep -m1 'Maximum resident set size' "$CHECK_OVER_LOG" | awk -F: '{gsub(/[^0-9]/,"",$2); print $2}')"
  if [ -z "$CHECK_OVER_RSS" ] || ! [[ "$CHECK_OVER_RSS" =~ ^[0-9]+$ ]] || [ "$CHECK_OVER_RSS" -le 0 ]; then
    echo "ERROR: missing or unparseable peak RSS in $CHECK_OVER_LOG" >&2
    exit 1
  fi
  echo "METRIC[route_a_check_over]: elapsed=$((T1 - T0))s peak_rss_kb=${CHECK_OVER_RSS} rc=${CHECK_OVER_RC}"
  if [ "$CHECK_OVER_RC" -ne 0 ]; then
    cat "$CHECK_OVER_LOG"
    echo "ERROR: check.py --over failed after over.sh succeeded" >&2
    exit 1
  fi
  if ! grep -q '^PASSED:' "$CHECK_OVER_LOG"; then
    cat "$CHECK_OVER_LOG"
    echo "ERROR: check.py --over missing PASSED: line" >&2
    exit 1
  fi
  grep -E '^PASSED:|declarations are kept' "$CHECK_OVER_LOG"
  if [ ! -f "$WORK_OVER/left-out.tsv" ] || [ -s "$WORK_OVER/left-out.tsv" ]; then
    echo "ERROR: $WORK_OVER/left-out.tsv missing or non-empty" >&2
    exit 1
  fi
  python3 - "$WORK_OVER/statements/axioms.txt" <<'PY'
import re, sys
from pathlib import Path
allowed = {"Prim.Axiom.ac", "Prim.Axiom.lem", "coded.Choice.eps"}
found = []
for line in Path(sys.argv[1]).read_text("utf-8").splitlines():
    if line.startswith("axiom "):
        m = re.match(r'^axiom "([^"]+)"', line)
        if not m or m.group(1) not in allowed:
            raise SystemExit(f"ERROR: invalid/disallowed axiom line: {line!r}")
        found.append(m.group(1))
if not found:
    raise SystemExit("ERROR: empty axioms.txt")
print("ROUTE_A_OVER_AXIOMS:", sorted(set(found)))
PY
  phase0a_guard "${GUARD_DIRS[@]}"
  python3 - "$WORK_OVER" <<'PY'
import glob, json, subprocess, sys
from pathlib import Path
work = Path(sys.argv[1])
antt_name = None
for p in sorted(glob.glob(str(work / "out/draft/*.jsonl"))):
    with open(p, encoding="utf-8") as f:
        mod = json.loads(next(f))["module"]
        for line in f:
            d = json.loads(line)
            if d.get("lean") == "CFDLean.Burgers.Rusanov.consistent":
                antt_name = f"proof.{mod}.{d['name']}"
if not antt_name:
    raise SystemExit("ERROR: CFDLean.Burgers.Rusanov.consistent not found in over.sh drafts")
proc = subprocess.run([
    "antt-core", "--hashes", "--kernel", "proved",
    "-j", "2", "--memory-limit", "8GiB", "--step-limit", "500000000",
    "--arena-nodes", "1073741823", "--allow-native-ext", "nat",
    "--allow-axioms", "Prim.Axiom.ac,Prim.Axiom.lem,coded.Choice.eps",
    "--show", antt_name, str(work / "cache"),
], capture_output=True, text=True)
if proc.returncode != 0:
    raise SystemExit(f"ERROR: antt-core --hashes --show failed for {antt_name}")
rests = [ln for ln in proc.stdout.splitlines() if ln.startswith("-- it rests on")]
if not rests:
    raise SystemExit(f"ERROR: missing '-- it rests on' for {antt_name}")
print(f"ATTRIBUTION_OVER[CFDLean.Burgers.Rusanov.consistent] -> {antt_name}: {rests[-1]}")
PY
  OVER_BYTES="$(du -sb "$WORK_OVER" | awk '{print $1}')"
  echo "ROUTE_A_OVER_STATUS=PASS"
elif [ "$OVER_RC" -eq 2 ] && grep -Fq "$EXPECTED_DIAG" "$OVER_LOG" && [ -f "$WORK_OVER/tables/roots.txt" ]; then
  ACTUAL_ROOTS_SHA="$(sha256sum "$WORK_OVER/tables/roots.txt" | awk '{print $1}')"
  EXPECTED_ROOTS_SHA="$(grep -m1 '^roots=' "$TOP_ML/tools/port/tables.sh" | cut -d= -f2)"
  echo "ROUTE_A_OVER_DIAG: $EXPECTED_DIAG"
  echo "ROUTE_A_OVER_ROOTS_SHA: actual=$ACTUAL_ROOTS_SHA expected=$EXPECTED_ROOTS_SHA"
  echo "ROUTE_A_OVER_STATUS=FAIL:tables_roots_hash_mismatch"
else
  tail -n 60 "$OVER_LOG" >&2
  echo "ERROR: over.sh failed unexpectedly (rc=$OVER_RC)" >&2
  exit 1
fi

# 4. Separate selective translation experiment on Lean 4.35.0 + Mathlib 56a00585
phase0a_guard "${GUARD_DIRS[@]}"
bash "$SCRIPT_DIR/phase0a_translate.sh" "$CO" "$WORK_SEL" \
  --imports CFDLean.Schemes.Burgers.Rusanov \
  --roots CFDLean.Burgers.Rusanov.consistent

phase0a_guard "${GUARD_DIRS[@]}"
FREE_4TB_END="$(free_bytes /media/rausa/4TB)"
FREE_SSD_END="$(free_bytes /media/rausa/cfdrattle_tc)"
CO_BYTES="$(du -sb "$CO" | awk '{print $1}')"
echo "ROUTE_A_DISK_BYTES: co=$CO_BYTES work_over=$OVER_BYTES free_4tb_start=$FREE_4TB_START free_4tb_end=$FREE_4TB_END free_ssd_start=$FREE_SSD_START free_ssd_end=$FREE_SSD_END"
echo "ROUTE_A_SELECTIVE_STATUS=PASS"
