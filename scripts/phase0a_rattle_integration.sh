#!/usr/bin/env bash
# Phase 0A.4: Native Rattle executable consuming bridged CFD_Lean theorem
# (CFDLean.Burgers.Rusanov.consistent).
# Usage: bash scripts/phase0a_rattle_integration.sh [--warm]
set -euo pipefail

WARM=0
if [ "${1:-}" = "--warm" ]; then
  WARM=1
  shift
fi
if [ $# -ne 0 ]; then
  echo "Usage: $0 [--warm]" >&2
  exit 2
fi

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
REPO_ROOT="$(cd "$SCRIPT_DIR/.." && pwd)"
cd "$REPO_ROOT"

source "$SCRIPT_DIR/env.sh"
source "$SCRIPT_DIR/env_lean.sh"
source "$SCRIPT_DIR/phase0a_guard.sh"

WORK_ML="$TOOLCHAIN_DIR/work_0a3_ml"
GEN_DIR="$REPO_ROOT/phase0a/rattle_bridge_smoke/generated"
GUARD_DIRS=("$TOOLCHAIN_DIR/cfd_lean_route_b" "$TOOLCHAIN_DIR/work_0a3" "$WORK_ML" "$TOOLCHAIN_DIR/translator_copy" "$TOOLCHAIN_DIR/tr-target")

free_bytes() {
  df -B1 --output=avail "$1" | tail -n 1 | tr -dc '0-9'
}

FREE_4TB_START="$(free_bytes /media/rausa/4TB)"
FREE_SSD_START="$(free_bytes /media/rausa/cfdrattle_tc)"

# 1. Run 0A-3 bridge to ensure fresh coded/ml/bridge artifacts from unmodified CFD_Lean ae314335
phase0a_guard "${GUARD_DIRS[@]}"
T0="$(date +%s)"
bash "$SCRIPT_DIR/phase0a_bridge.sh"
T1="$(date +%s)"
echo "METRIC[rattle_integration_bridge]: elapsed=$((T1 - T0))s"

# 2. Stage coded, ml, and bridge into gitignored phase0a/rattle_bridge_smoke/generated/
phase0a_guard "${GUARD_DIRS[@]}"
rm -rf "$GEN_DIR"
mkdir -p "$GEN_DIR/coded" "$GEN_DIR/ml" "$GEN_DIR/bridge"

cp -r "$REPO_ROOT/rattle/antt/mathlib/coded/src" "$GEN_DIR/coded/src"
cat > "$GEN_DIR/coded/antt-project.json" <<'EOF'
{
  "name": "coded",
  "mounts": {
    "std": "../../../../external/rattle/antt/lib"
  },
  "native-extensions": ["nat"],
  "axioms": ["Prim.Axiom.ac", "Prim.Axiom.lem", "coded.Choice.eps"]
}
EOF
cat > "$GEN_DIR/coded/BUILD.bazel" <<'EOF'
load("@rattle//bazel:antt.bzl", "antt_library")

antt_library(
    name = "coded",
    axioms = ["coded.Choice.eps"],
    jobs = 2,
    visibility = ["//phase0a/rattle_bridge_smoke:__subpackages__"],
)
EOF

cp -r "$WORK_ML/tree/src" "$GEN_DIR/ml/src"
cat > "$GEN_DIR/ml/antt-project.json" <<'EOF'
{
  "name": "ml",
  "mounts": {
    "std": "../../../../external/rattle/antt/lib",
    "native": "../../../../external/rattle/antt/lib/native",
    "coded": "../coded"
  },
  "native-extensions": ["nat"],
  "axioms": ["Prim.Axiom.ac", "Prim.Axiom.lem", "coded.Choice.eps"]
}
EOF
cat > "$GEN_DIR/ml/BUILD.bazel" <<'EOF'
load("@rattle//bazel:antt.bzl", "antt_library")

antt_library(
    name = "ml",
    axioms = ["coded.Choice.eps"],
    jobs = 2,
    deps = ["//phase0a/rattle_bridge_smoke/generated/coded:coded"],
    visibility = ["//phase0a/rattle_bridge_smoke:__subpackages__"],
)
EOF

cp -r "$REPO_ROOT/phase0a/bridge/src" "$GEN_DIR/bridge/src"
cat > "$GEN_DIR/bridge/antt-project.json" <<'EOF'
{
  "name": "bridge",
  "mounts": {
    "std": "../../../../external/rattle/antt/lib",
    "native": "../../../../external/rattle/antt/lib/native",
    "reals": "../../../../external/rattle/antt/lib/reals",
    "reals_classical": "../../../../external/rattle/antt/lib/reals-classical",
    "coded": "../coded",
    "ml": "../ml"
  },
  "native-extensions": ["nat"],
  "axioms": ["Prim.Axiom.ac", "Prim.Axiom.lem", "coded.Choice.eps"]
}
EOF
cat > "$GEN_DIR/bridge/BUILD.bazel" <<'EOF'
load("@rattle//bazel:antt.bzl", "antt_library")

antt_library(
    name = "bridge",
    axioms = ["coded.Choice.eps"],
    jobs = 2,
    deps = [
        "@rattle//antt:reals",
        "@rattle//antt:reals_classical",
        "//phase0a/rattle_bridge_smoke/generated/coded:coded",
        "//phase0a/rattle_bridge_smoke/generated/ml:ml",
    ],
    visibility = ["//phase0a/rattle_bridge_smoke:__subpackages__"],
)
EOF

# 3. Verify proofs/Lib.antt calls bridge.Bridge.burgers_rusanov_consistent and diff vs no_bridge/proofs/Lib.antt
if ! grep -Fq 'burgers_rusanov_consistent' "$REPO_ROOT/phase0a/rattle_bridge_smoke/proofs/Lib.antt"; then
  echo "ERROR: proofs/Lib.antt does not call burgers_rusanov_consistent" >&2
  exit 1
fi
DIFF_OUT="$(diff -u "$REPO_ROOT/phase0a/rattle_bridge_smoke/proofs/Lib.antt" "$REPO_ROOT/phase0a/rattle_bridge_smoke/no_bridge/proofs/Lib.antt" || true)"
DIFF_BODY="$(printf '%s\n' "$DIFF_OUT" | grep -E '^[+-]' | grep -Ev '^(\+\+\+|---)')"
EXPECTED_DIFF_BODY="$(cat <<'DIFFEOF'
-      let err_rf =
-        subst (λ z. Real.◌≤◌ (Real.abs (Real.◌-◌ (real (physical_flux_ieee known.args.u)) z)) eps_pflux)
-          (sym (burgers_rusanov_consistent (real known.args.u))) err_pf in
-      (refl, pf_fin, err_rf)
+      (refl, pf_fin, err_pf)
DIFFEOF
)"
if [ "$DIFF_BODY" != "$EXPECTED_DIFF_BODY" ]; then
  echo "ERROR: unexpected diff between positive and no_bridge proofs/Lib.antt:" >&2
  echo "$DIFF_OUT" >&2
  exit 1
fi
echo "=== PROOF_DIFF (positive vs no_bridge) ==="
echo "$DIFF_OUT"
echo "=== END PROOF_DIFF ==="

# 4. Positive verified build via scripts/verified_build.sh with RSS sampler (every 10s)
phase0a_guard "${GUARD_DIRS[@]}"
RSS_FILE="$(mktemp)"
cleanup_rss() {
  if [ -n "${SAMPLER_PID:-}" ]; then
    kill "$SAMPLER_PID" 2>/dev/null || true
    wait "$SAMPLER_PID" 2>/dev/null || true
  fi
  rm -f "$RSS_FILE"
}
trap cleanup_rss EXIT

(
  max_kb=0
  while true; do
    cur_kb="$(ps -eo comm=,rss= | awk '$1 ~ /^(java|bazel|rattle|antt)/ {s+=$2} END {print s+0}')"
    if [ "$cur_kb" -gt "$max_kb" ]; then
      max_kb="$cur_kb"
      echo "$max_kb" > "$RSS_FILE"
    fi
    sleep 10
  done
) &
SAMPLER_PID=$!

VB_ARGS=(--allow-axioms "Prim.Axiom.lem,coded.Choice.eps")
if [ "$WARM" -eq 1 ]; then
  VB_ARGS=(--warm "${VB_ARGS[@]}")
fi

T0="$(date +%s)"
bash "$SCRIPT_DIR/verified_build.sh" "${VB_ARGS[@]}" \
  //phase0a/rattle_bridge_smoke:rattle_bridge_smoke \
  phase0a/rattle_bridge_smoke/rattle_bridge_smoke
T1="$(date +%s)"

kill "$SAMPLER_PID" 2>/dev/null || true
wait "$SAMPLER_PID" 2>/dev/null || true
SAMPLER_PID=""

PEAK_RSS_KB="$(cat "$RSS_FILE" 2>/dev/null || echo 0)"
echo "METRIC[rattle_bridge_smoke_build]: elapsed=$((T1 - T0))s peak_combined_rss_kb=${PEAK_RSS_KB}"

# Confirm both expected axioms are present in .verdict.axioms
AX_FILE="$REPO_ROOT/bazel-bin/phase0a/rattle_bridge_smoke/rattle_bridge_smoke.verdict.axioms"
echo "=== VERDICT AXIOMS ($AX_FILE) ==="
cat "$AX_FILE"
echo "=== END VERDICT AXIOMS ==="
for req_ax in Prim.Axiom.lem coded.Choice.eps; do
  if ! grep -Fq "$req_ax" "$AX_FILE"; then
    echo "ERROR: expected axiom $req_ax missing from $AX_FILE" >&2
    exit 1
  fi
done

# 5. Controlled negative test 1: rattle_bridge_smoke.no_axioms (axioms = [])
phase0a_guard "${GUARD_DIRS[@]}"
NEG1_LOG="$(mktemp)"
NEG1_RC=0
taskset -c 0,1 bazel --nohome_rc --nosystem_rc build \
  --disk_cache= --remote_cache= --define checked=off --lockfile_mode=off \
  //phase0a/rattle_bridge_smoke:rattle_bridge_smoke.no_axioms > "$NEG1_LOG" 2>&1 || NEG1_RC=$?
if [ "$NEG1_RC" -eq 0 ]; then
  rm -f "$NEG1_LOG"
  echo "ERROR: negative test rattle_bridge_smoke.no_axioms unexpectedly passed" >&2
  exit 1
fi
if ! grep -Fq "rests on the axiom" "$NEG1_LOG" || ! grep -Eq 'Prim\.Axiom\.lem|coded\.Choice\.eps' "$NEG1_LOG"; then
  tail -n 50 "$NEG1_LOG" >&2
  rm -f "$NEG1_LOG"
  echo "ERROR: negative test rattle_bridge_smoke.no_axioms did not fail with expected axiom diagnostic" >&2
  exit 1
fi
echo "NEGATIVE_TEST[no_axioms]=PASS (rc=$NEG1_RC, matched 'rests on the axiom' + axiom name)"
grep -E 'rests on the axiom|Prim\.Axiom\.lem|coded\.Choice\.eps' "$NEG1_LOG" | head -n 5
rm -f "$NEG1_LOG"

# 6. Controlled negative test 2: no_bridge:rattle_bridge_smoke.no_bridge
phase0a_guard "${GUARD_DIRS[@]}"
NEG2_LOG="$(mktemp)"
NEG2_RC=0
taskset -c 0,1 bazel --nohome_rc --nosystem_rc build \
  --disk_cache= --remote_cache= --define checked=off --lockfile_mode=off \
  //phase0a/rattle_bridge_smoke/no_bridge:rattle_bridge_smoke.no_bridge > "$NEG2_LOG" 2>&1 || NEG2_RC=$?
if [ "$NEG2_RC" -eq 0 ]; then
  rm -f "$NEG2_LOG"
  echo "ERROR: negative test rattle_bridge_smoke.no_bridge unexpectedly passed" >&2
  exit 1
fi
NO_BRIDGE_LINE="$(grep -Fn '(refl, pf_fin, err_pf)' "$REPO_ROOT/phase0a/rattle_bridge_smoke/no_bridge/proofs/Lib.antt" | head -n 1 | cut -d: -f1)"
if [ -z "$NO_BRIDGE_LINE" ]; then
  rm -f "$NEG2_LOG"
  echo "ERROR: could not locate '(refl, pf_fin, err_pf)' in no_bridge/proofs/Lib.antt" >&2
  exit 1
fi
if ! grep -Fq "no_bridge/proofs/Lib.antt:${NO_BRIDGE_LINE}" "$NEG2_LOG" || ! grep -Fq "expected type \`RusanovConstErr" "$NEG2_LOG"; then
  tail -n 50 "$NEG2_LOG" >&2
  rm -f "$NEG2_LOG"
  echo "ERROR: negative test rattle_bridge_smoke.no_bridge did not fail on burgers_rusanov_flux_const RusanovConstErr postcondition" >&2
  exit 1
fi
echo "NEGATIVE_TEST[no_bridge]=PASS (rc=$NEG2_RC, matched no_bridge/proofs/Lib.antt:${NO_BRIDGE_LINE} + expected type RusanovConstErr)"
grep -E "no_bridge/proofs/Lib.antt:${NO_BRIDGE_LINE}|expected type \`RusanovConstErr|but this has type" "$NEG2_LOG" | head -n 8
rm -f "$NEG2_LOG"

phase0a_guard "${GUARD_DIRS[@]}"
FREE_4TB_END="$(free_bytes /media/rausa/4TB)"
FREE_SSD_END="$(free_bytes /media/rausa/cfdrattle_tc)"
echo "RATTLE_INTEGRATION_DISK: free_4tb_start=$FREE_4TB_START free_4tb_end=$FREE_4TB_END free_ssd_start=$FREE_SSD_START free_ssd_end=$FREE_SSD_END"
echo "RATTLE_INTEGRATION_STATUS=PASS"
