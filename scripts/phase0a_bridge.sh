#!/usr/bin/env bash
# Phase 0A.3: Reusable Lean Real <-> Native AnTT reals.Dedekind.ℝ bridge verification.
# Compiles phase0a/bridge/CFDBridge.lean against unmodified CFD_Lean (pin ae314335),
# translates CFDBridge.{burgers_rusanov_consistent,burgers_rusanov_step_bounds} via
# scripts/phase0a_translate.sh, and checks phase0a/bridge/src with both antt and
# antt-core --kernel both.
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
REPO_ROOT="$(cd "$SCRIPT_DIR/.." && pwd)"
cd "$REPO_ROOT"

source "$SCRIPT_DIR/env.sh"
source "$SCRIPT_DIR/env_lean.sh"
source "$SCRIPT_DIR/phase0a_guard.sh"

PIN_CFD_LEAN="ae3143357c1dcd554c7ce694e6f582c64d1b3b1d"
PIN_MATHLIB_436="fc4f59e577feb1a4956671bc04ac18aaaf8cd842"
ANTT_DIR="$REPO_ROOT/rattle/antt"
CO="$TOOLCHAIN_DIR/cfd_lean_route_b"
WORK="$TOOLCHAIN_DIR/work_0a3"
WORK_ML="$TOOLCHAIN_DIR/work_0a3_ml"
BRIDGE_LEAN="$REPO_ROOT/phase0a/bridge/CFDBridge.lean"
BRIDGE_SRC="$REPO_ROOT/phase0a/bridge/src"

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

# Reject sorry / warn.sorry tokens in CFDBridge.lean
if grep -nE '\bsorry\b|warn\.sorry' "$BRIDGE_LEAN"; then
  echo "ERROR: forbidden sorry/warn.sorry token in $BRIDGE_LEAN" >&2
  exit 1
fi

# 2. Build CFD_Lean Burgers dependencies
phase0a_guard "${GUARD_DIRS[@]}"
T0="$(date +%s)"
(cd "$CO" && lake build CFDLean.Schemes.Burgers.Rusanov CFDLean.Schemes.Burgers.RusanovStability)
T1="$(date +%s)"
echo "METRIC[bridge_lake_build]: elapsed=$((T1 - T0))s"

# 3. Compile CFDBridge.lean with lean -E hasSorry into .toolchain/work_0a3/lean/CFDBridge.olean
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

if ! run_timed "compile_cfdbridge" "$WORK/logs/compile_cfdbridge.log" \
  bash -euo pipefail -c "cd '$REPO_ROOT/phase0a/bridge' && '$LEAN_BIN' -E hasSorry -o '$WORK/lean/CFDBridge.olean' CFDBridge.lean"; then
  cat "$WORK/logs/compile_cfdbridge.log"
  echo "ERROR: CFDBridge.lean compilation failed" >&2
  exit 1
fi

# 4. Translate CFDBridge theorems via scripts/phase0a_translate.sh
phase0a_guard "${GUARD_DIRS[@]}"
bash "$SCRIPT_DIR/phase0a_translate.sh" "$CO" "$WORK_ML" \
  --extra-lean-dir "$WORK/lean" \
  --imports CFDBridge \
  --roots CFDBridge.burgers_rusanov_consistent,CFDBridge.burgers_rusanov_step_bounds

# 5. Lay out AnTT bridge project and check with antt report (zero holes)
phase0a_guard "${GUARD_DIRS[@]}"
BRIDGE_PROJ="$WORK/bridge_proj"
mkdir -p "$BRIDGE_PROJ"
cp -r "$BRIDGE_SRC" "$BRIDGE_PROJ/src"
cat > "$BRIDGE_PROJ/antt-project.json" <<EOF
{
  "name": "bridge",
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
  echo "ERROR: antt report failed on phase0a/bridge/src" >&2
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

# 6. Dual-kernel antt-core verification of both bridged native reals.Dedekind.ℝ theorems
phase0a_guard "${GUARD_DIRS[@]}"
CORE_OUT="$WORK/logs/bridge_core.log"
if ! run_timed "bridge_antt_core_both" "$CORE_OUT" \
  antt-core --kernel both -j "${JOBS:-2}" --memory-limit 8GiB --step-limit 500000000 \
  --arena-nodes 1073741823 --allow-native-ext nat \
  --allow-axioms Prim.Axiom.ac,Prim.Axiom.lem,coded.Choice.eps \
  --show ml.Base.Choice.eps_exists \
  --show bridge.Bridge.burgers_rusanov_consistent \
  --show bridge.Bridge.burgers_rusanov_step_bounds \
  "$WORK_ML/cache"; then
  tail -n 60 "$CORE_OUT"
  echo "ERROR: antt-core --kernel both failed on bridge" >&2
  exit 1
fi

python3 - "$CORE_OUT" "$WORK/axioms.txt" <<'PY'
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

expected_sigs = [
    '"bridge.Bridge.burgers_rusanov_consistent" : (u : "reals.Dedekind.ℝ") → "std.Path.◌≡◌" {1} "reals.Dedekind.ℝ" ("bridge.Statement.rusanov_flux" u u) ("bridge.Statement.physical_flux" u)',
    '"bridge.Bridge.burgers_rusanov_step_bounds" : (lam : "reals.Dedekind.ℝ") → (u : "std.List.Defs.List" {1} "reals.Dedekind.ℝ") → (m : "reals.Dedekind.ℝ") → (M : "reals.Dedekind.ℝ") → (i : "Prim.Native.Nat.ℕ") → "Prim.Native.Nat.◌<◌" i (\\nat 8) → "reals.Field.CompleteField.◌≤◌" {1} "reals.Dedekind.ℝ" "reals.Dedekind.RealField.ℝ_field" ("reals.Field.CompleteField.𝟘" {1} "reals.Dedekind.ℝ" "reals.Dedekind.RealField.ℝ_field") lam → ((j : "Prim.Native.Nat.ℕ") → "Prim.Native.Nat.◌<◌" j (\\nat 8) → "reals.Field.CompleteField.◌≤◌" {1} "reals.Dedekind.ℝ" "reals.Dedekind.RealField.ℝ_field" ("reals.Field.CompleteField.◌*◌" {1} "reals.Dedekind.ℝ" "reals.Dedekind.RealField.ℝ_field" lam ("bridge.Statement.wave_speed" ("bridge.Statement.cell_r" u j) ("bridge.Statement.cell_r" u ("bridge.Statement.next8" j)))) ("reals.Field.CompleteField.rat" {1} "reals.Dedekind.ℝ" "reals.Dedekind.RealField.ℝ_field" ("native.Rat.Defs.◌//◌" (\\nat 1) (\\nat 2)))) → ((j : "Prim.Native.Nat.ℕ") → "Prim.Native.Nat.◌<◌" j (\\nat 8) → "reals.Field.CompleteField.◌≤◌" {1} "reals.Dedekind.ℝ" "reals.Dedekind.RealField.ℝ_field" m ("bridge.Statement.cell_r" u j) × "reals.Field.CompleteField.◌≤◌" {1} "reals.Dedekind.ℝ" "reals.Dedekind.RealField.ℝ_field" ("bridge.Statement.cell_r" u j) M) → "reals.Field.CompleteField.◌≤◌" {1} "reals.Dedekind.ℝ" "reals.Dedekind.RealField.ℝ_field" m ("bridge.Statement.step_cell_exact" lam u i) × "reals.Field.CompleteField.◌≤◌" {1} "reals.Dedekind.ℝ" "reals.Dedekind.RealField.ℝ_field" ("bridge.Statement.step_cell_exact" lam u i) M',
]
for sig in expected_sigs:
    if sig not in lines:
        raise SystemExit(f"ERROR: expected exact theorem signature missing from antt-core --show output:\n  {sig}")
checked = [ln for ln in lines if ln.startswith("checked: ")]
print(f"BRIDGE_CORE_BOTH=PASS ({checked[-1] if checked else 'checked'}, axioms={sorted(found_axioms)})")
PY

# 7. Per-theorem antt-core --hashes --kernel proved --show attribution
phase0a_guard "${GUARD_DIRS[@]}"
for sym in ml.Base.Choice.eps_exists bridge.Bridge.burgers_rusanov_consistent bridge.Bridge.burgers_rusanov_step_bounds; do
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
echo "BRIDGE_STATUS=PASS"
