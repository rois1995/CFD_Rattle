#!/usr/bin/env bash
# Phase 1A Risk 3 (E1-R3): bridge three CFD_Lean 1D Euler theorems (pin ae314335) to native
# reals.Dedekind.ℝ. Compiles euler1d/bridge/CFDEulerBridge.lean on top of phase0a/bridge/CFDBridge.lean,
# translates its three theorems with scripts/phase0a_translate.sh, and checks euler1d/bridge/src
# with antt and with antt-core --kernel both. Also covers euler_bridge.Cfl.euler_step_positive (E1-5).
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
REPO_ROOT="$(cd "$SCRIPT_DIR/.." && pwd)"
cd "$REPO_ROOT"

unset JAVA_HOME
source "$SCRIPT_DIR/env.sh"
source "$SCRIPT_DIR/env_lean.sh"
source "$SCRIPT_DIR/phase0a_guard.sh"

PIN_CFD_LEAN="ae3143357c1dcd554c7ce694e6f582c64d1b3b1d"
PIN_MATHLIB_436="fc4f59e577feb1a4956671bc04ac18aaaf8cd842"
ANTT_DIR="$REPO_ROOT/rattle/antt"
CO="$TOOLCHAIN_DIR/cfd_lean_route_b"
WORK="$TOOLCHAIN_DIR/work_e1r3"
WORK_ML="$TOOLCHAIN_DIR/work_e1r3_ml"
BASE_LEAN="$REPO_ROOT/phase0a/bridge/CFDBridge.lean"
BASE_FACTS="$REPO_ROOT/phase0a/bridge/src/Facts.antt"
BRIDGE_LEAN="$REPO_ROOT/euler1d/bridge/CFDEulerBridge.lean"
BRIDGE_SRC="$REPO_ROOT/euler1d/bridge/src"

GUARD_DIRS=("$CO" "$WORK" "$WORK_ML" "$TOOLCHAIN_DIR/translator_copy" "$TOOLCHAIN_DIR/tr-target")
phase0a_guard "${GUARD_DIRS[@]}"

free_bytes() {
  df -B1 --output=avail "$1" | tail -n 1 | tr -dc '0-9'
}

run_timed() {
  local label="$1"
  local log_file="$2"
  shift 2
  local t0 t1 elapsed rss
  t0="$(date +%s)"
  local rc=0
  /usr/bin/time -v "$@" > "$log_file" 2>&1 || rc=$?
  t1="$(date +%s)"
  elapsed=$((t1 - t0))
  rss="$(grep -m1 'Maximum resident set size' "$log_file" | awk -F: '{gsub(/[^0-9]/,"",$2); print $2}')"
  if [ -z "$rss" ] || ! [[ "$rss" =~ ^[0-9]+$ ]] || [ "$rss" -le 0 ]; then
    echo "ERROR: missing or unparseable peak RSS in $log_file for $label" >&2
    return 1
  fi
  echo "METRIC[$label]: elapsed=${elapsed}s peak_rss_kb=${rss} rc=${rc}"
  return "$rc"
}

FREE_4TB_START="$(free_bytes /media/rausa/4TB)"
FREE_SSD_START="$(free_bytes /media/rausa/cfdrattle_tc)"

# 1. Verify unmodified CFD_Lean checkout, Lean 4.36.0 inside $ELAN_HOME, and pinned clean Mathlib
if [ ! -d "$CO/.git" ]; then
  echo "ERROR: $CO missing; run scripts/phase0a_route_b.sh --compat first" >&2
  exit 1
fi
ACTUAL_HEAD="$(git -C "$CO" rev-parse HEAD)"
if [ "$ACTUAL_HEAD" != "$PIN_CFD_LEAN" ]; then
  echo "ERROR: $CO HEAD is $ACTUAL_HEAD, expected $PIN_CFD_LEAN" >&2
  exit 1
fi
CO_STATUS="$(git -C "$CO" status --porcelain)"
if [ -n "$CO_STATUS" ]; then
  echo "ERROR: $CO working tree is not clean" >&2
  exit 1
fi
MATHLIB_DIR="$CO/.lake/packages/mathlib"
MATHLIB_HEAD="$(git -C "$MATHLIB_DIR" rev-parse HEAD)"
if [ "$MATHLIB_HEAD" != "$PIN_MATHLIB_436" ]; then
  echo "ERROR: Mathlib HEAD is $MATHLIB_HEAD, expected $PIN_MATHLIB_436" >&2
  exit 1
fi
MATHLIB_STATUS="$(git -C "$MATHLIB_DIR" status --porcelain)"
if [ -n "$MATHLIB_STATUS" ]; then
  echo "ERROR: Mathlib checkout is not clean" >&2
  exit 1
fi

LEAN_VER="$(cd "$CO" && lean --version)"
case "$LEAN_VER" in
  *"version 4.36.0,"*) ;;
  *) echo "ERROR: unexpected Lean version: $LEAN_VER" >&2; exit 1 ;;
esac
LEAN_PREFIX="$(cd "$CO" && lean --print-prefix)"
LEAN_PREFIX_REAL="$(realpath "$LEAN_PREFIX")"
ELAN_REAL="$(realpath "$TOOLCHAIN_DIR/elan")"
case "$LEAN_PREFIX_REAL" in
  "$ELAN_REAL"/*) ;;
  *) echo "ERROR: lean --print-prefix ($LEAN_PREFIX_REAL) is outside $ELAN_REAL" >&2; exit 1 ;;
esac

# Reject sorry in Lean, and check that each transported theorem uses its CFD_Lean source theorem
if grep -nE '\bsorry\b|warn\.sorry|\baxiom\b' "$BASE_LEAN" "$BRIDGE_LEAN"; then
  echo "ERROR: forbidden sorry/axiom token in a bridge file" >&2
  exit 1
fi

# 2. Build the CFD_Lean dependencies
phase0a_guard "${GUARD_DIRS[@]}"
T0="$(date +%s)"
(cd "$CO" && lake build CFDLean.Schemes.Burgers.Rusanov CFDLean.Schemes.Burgers.RusanovStability CFDLean.Schemes.Euler.FV1DPositivity)
T1="$(date +%s)"
echo "METRIC[bridge_lake_build]: elapsed=$((T1 - T0))s"

# 3. Compile both bridge files with lean -E hasSorry
phase0a_guard "${GUARD_DIRS[@]}"
rm -rf "$WORK"
mkdir -p "$WORK/lean" "$WORK/logs"

LEAN_SYSROOT="$LEAN_PREFIX"
LEAN_BIN="$LEAN_SYSROOT/bin/lean"
LEAN_PATH="$WORK/lean:$CO/.lake/build/lib/lean"
for p in "$CO"/.lake/packages/*/; do
  LEAN_PATH+=":${p}.lake/build/lib/lean"
done
export LEAN_SYSROOT LEAN_PATH LEAN_STACK_SIZE_KB=2000000

for src in "$BASE_LEAN" "$BRIDGE_LEAN"; do
  name="$(basename "$src" .lean)"
  if ! run_timed "compile_$name" "$WORK/logs/compile_$name.log" \
    bash -euo pipefail -c "cd '$(dirname "$src")' && '$LEAN_BIN' -E hasSorry -o '$WORK/lean/$name.olean' $name.lean"; then
    cat "$WORK/logs/compile_$name.log"
    echo "ERROR: $name.lean compilation failed" >&2
    exit 1
  fi
done

# 3b. Each transported theorem must depend on its CFD_Lean source theorem
cat > "$WORK/lean/Uses.lean" <<'EOF'
import CFDEulerBridge
import Lean
open Lean

partial def reach (env : Environment) (goal : Name) (todo : List Name) (seen : NameSet) : Bool :=
  match todo with
  | [] => false
  | n :: rest =>
    if n == goal then true
    else if seen.contains n || !(`CFDEulerBridge).isPrefixOf (privateToUserName n) then
      reach env goal rest (seen.insert n)
    else match env.find? n with
      | some c => reach env goal ((c.value? (allowOpaque := true)).elim [] (·.getUsedConstants.toList) ++ rest) (seen.insert n)
      | none => reach env goal rest (seen.insert n)

run_cmd do
  let env ← getEnv
  for (t, s) in [
      (`CFDEulerBridge.euler_step_admissible, `CFDLean.Euler1D.step_admissible),
      (`CFDEulerBridge.euler_face_consistent, `CFDLean.Euler1D.face_consistent),
      (`CFDEulerBridge.euler_pressure_of_primitive, `CFDLean.pressure_toConservative)] do
    unless reach env s [t] {} do throwError "{t} does not use {s}"
    logInfo m!"USES {t} <- {s}"
EOF
if ! run_timed "source_theorems" "$WORK/logs/uses.log" "$LEAN_BIN" "$WORK/lean/Uses.lean" \
  || [ "$(grep -c 'USES CFDEulerBridge' "$WORK/logs/uses.log")" -ne 3 ]; then
  cat "$WORK/logs/uses.log"
  echo "ERROR: a transported theorem does not use its CFD_Lean source theorem" >&2
  exit 1
fi
grep 'USES CFDEulerBridge' "$WORK/logs/uses.log"

# 4. Translate the CFDEulerBridge theorems via scripts/phase0a_translate.sh
phase0a_guard "${GUARD_DIRS[@]}"
bash "$SCRIPT_DIR/phase0a_translate.sh" "$CO" "$WORK_ML" \
  --extra-lean-dir "$WORK/lean" \
  --imports CFDEulerBridge \
  --roots CFDEulerBridge.euler_face_consistent,CFDEulerBridge.euler_pressure_of_primitive,CFDEulerBridge.euler_step_admissible

# 5. Lay out AnTT bridge project and check with antt report (zero holes)
phase0a_guard "${GUARD_DIRS[@]}"
BRIDGE_PROJ="$WORK/bridge_proj"
mkdir -p "$BRIDGE_PROJ"
cp -r "$BRIDGE_SRC" "$BRIDGE_PROJ/src"
cp "$BASE_FACTS" "$BRIDGE_PROJ/src/Facts.antt"
cat > "$BRIDGE_PROJ/antt-project.json" <<EOF
{
  "name": "euler_bridge",
  "mounts": {
    "std": "$ANTT_DIR/lib",
    "native": "$ANTT_DIR/lib/native",
    "reals": "$ANTT_DIR/lib/reals",
    "reals_classical": "$ANTT_DIR/lib/reals-classical",
    "coded": "$WORK_ML/coded",
    "ml": "$WORK_ML/tree"
  },
  "native-extensions": ["nat"],
  "axioms": ["Prim.Axiom.ac", "Prim.Axiom.lem", "coded.Choice.eps"]
}
EOF

if ! run_timed "bridge_antt_report" "$WORK/logs/bridge_antt_report.log" \
  env ANTT_CACHE_DIR="$WORK_ML/cache" TERM=dumb \
  antt report -j "${JOBS:-2}" --memory-limit 8GiB --step-limit 500000000 "$BRIDGE_PROJ/src"; then
  cat "$WORK/logs/bridge_antt_report.log"
  echo "ERROR: antt report failed on euler1d/bridge/src" >&2
  exit 1
fi

python3 - "$WORK/logs/bridge_antt_report.log" <<'PY'
import json, sys
from pathlib import Path
raw = Path(sys.argv[1]).read_text("utf-8")
start = raw.find("{")
end = raw.rfind("}")
if start < 0 or end < 0:
    raise SystemExit("ERROR: no JSON object in antt report output")
doc = json.loads(raw[start:end + 1])
verdict = doc.get("verdict")
if verdict not in ("accepted", "accepted:with-axioms"):
    raise SystemExit(f"ERROR: unexpected antt report verdict: {verdict!r}")
for m in doc["modules"]:
    f = m["checked_file"]
    found = f["found"] in ("held", "stands-as-judged")
    if f["in_part"] or not (found or f["wrote"] == "a-checked-file"):
        raise SystemExit(f"ERROR: module {m['name']} not written cleanly to cache")
    for d in m["declaration_reports"]:
        if d["status"] == "axiom" and m["name"] == "coded.Choice" and d["name"] == "eps":
            continue
        if d["status"] != "admitted":
            raise SystemExit(f"ERROR: declaration {d} in {m['name']} not admitted")
print(f"BRIDGE_ANTT_REPORT=PASS (verdict={verdict}, modules={len(doc['modules'])})")
PY

# 6. Dual-kernel antt-core verification of the bridged native reals.Dedekind.ℝ theorems
phase0a_guard "${GUARD_DIRS[@]}"
CORE_OUT="$WORK/logs/bridge_core.log"
if ! run_timed "bridge_antt_core_both" "$CORE_OUT" \
  antt-core --kernel both -j "${JOBS:-2}" --memory-limit 8GiB --step-limit 500000000 \
  --arena-nodes 1073741823 --allow-native-ext nat \
  --allow-axioms Prim.Axiom.ac,Prim.Axiom.lem,coded.Choice.eps \
  --show ml.Base.Choice.eps_exists \
  --show euler_bridge.Bridge.euler_face_consistent \
  --show euler_bridge.Bridge.euler_pressure_of_primitive \
  --show euler_bridge.Bridge.euler_step_admissible \
  --show euler_bridge.Cfl.euler_step_positive \
  "$WORK_ML/cache"; then
  tail -n 60 "$CORE_OUT"
  echo "ERROR: antt-core --kernel both failed on bridge" >&2
  exit 1
fi

python3 - "$CORE_OUT" "$WORK/axioms.txt" "$REPO_ROOT/euler1d/bridge/signatures.txt" <<'PY'
import re, sys
from pathlib import Path

text = Path(sys.argv[1]).read_text("utf-8")
lines = text.splitlines()
if "passed" not in lines:
    raise SystemExit("ERROR: antt-core output missing 'passed'")

allowed = {"Prim.Axiom.ac", "Prim.Axiom.lem", "coded.Choice.eps"}
axiom_lines = []
found_axioms = set()
for idx, ln in enumerate(lines, 1):
    if ln.startswith("axiom "):
        m = re.match(r'^axiom "([^"]+)"', ln)
        if not m:
            raise SystemExit(f"ERROR: unparseable axiom line {idx}: {ln!r}")
        if m.group(1) not in allowed:
            raise SystemExit(f"ERROR: disallowed axiom {m.group(1)!r} at line {idx}")
        found_axioms.add(m.group(1))
        axiom_lines.append(ln)
if not axiom_lines:
    raise SystemExit("ERROR: no axioms found in antt-core output")
Path(sys.argv[2]).write_text("\n".join(axiom_lines) + "\n", "utf-8")

# Exact statements of the four theorems, and of every definition they use from Statement.antt
shown = sorted({ln for ln in lines if ln.startswith('"euler_bridge.')})
expected = sorted(Path(sys.argv[3]).read_text("utf-8").splitlines())
if sum(ln.startswith(('"euler_bridge.Bridge.euler_', '"euler_bridge.Cfl.euler_')) for ln in expected) != 4:
    raise SystemExit("ERROR: signatures.txt must hold 4 theorem statements")
if shown != expected:
    for ln in sorted(set(shown) ^ set(expected)):
        print(("+ " if ln in shown else "- ") + ln[:400])
    raise SystemExit("ERROR: antt-core --show differs from euler1d/bridge/signatures.txt")
checked = [ln for ln in lines if ln.startswith("checked: ")]
print(f"BRIDGE_CORE_BOTH=PASS ({checked[-1] if checked else 'checked'}, axioms={sorted(found_axioms)})")
PY

# 7. Per-theorem antt-core --hashes --kernel proved --show attribution
phase0a_guard "${GUARD_DIRS[@]}"
for sym in ml.Base.Choice.eps_exists euler_bridge.Bridge.euler_face_consistent \
  euler_bridge.Bridge.euler_pressure_of_primitive euler_bridge.Bridge.euler_step_admissible \
  euler_bridge.Cfl.euler_step_positive; do
  ATTR_OUT="$(antt-core --hashes --kernel proved -j "${JOBS:-2}" --memory-limit 8GiB --step-limit 500000000 \
    --arena-nodes 1073741823 --allow-native-ext nat \
    --allow-axioms Prim.Axiom.ac,Prim.Axiom.lem,coded.Choice.eps \
    --show "$sym" "$WORK_ML/cache")"
  RESTS="$(printf '%s\n' "$ATTR_OUT" | grep '^-- it rests on' | tail -n 1 || true)"
  if [ -z "$RESTS" ]; then
    echo "ERROR: missing attribution line for $sym" >&2
    exit 1
  fi
  echo "BRIDGE_ATTRIBUTION[$sym]: $RESTS"
done

phase0a_guard "${GUARD_DIRS[@]}"
FREE_4TB_END="$(free_bytes /media/rausa/4TB)"
FREE_SSD_END="$(free_bytes /media/rausa/cfdrattle_tc)"
WORK_BYTES="$(du -sb "$WORK" | awk '{print $1}')"
WORK_ML_BYTES="$(du -sb "$WORK_ML" | awk '{print $1}')"
echo "BRIDGE_DISK_BYTES: work=$WORK_BYTES work_ml=$WORK_ML_BYTES free_4tb_start=$FREE_4TB_START free_4tb_end=$FREE_4TB_END free_ssd_start=$FREE_SSD_START free_ssd_end=$FREE_SSD_END"
echo "E1_R3_STATUS=PASS"
