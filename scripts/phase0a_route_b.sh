#!/usr/bin/env bash
# Phase 0A.2 Route (b) compatibility & progressive translation test:
#   Unmodified CFD_Lean (pin ae314335, Lean 4.36.0 + Mathlib fc4f59e5).
# Usage: bash scripts/phase0a_route_b.sh --compat | --progressive
set -euo pipefail

MODE="${1:-}"
if [ "$MODE" != "--compat" ] && [ "$MODE" != "--progressive" ]; then
  echo "Usage: $0 --compat | --progressive" >&2
  exit 2
fi

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
REPO_ROOT="$(cd "$SCRIPT_DIR/.." && pwd)"
cd "$REPO_ROOT"

source "$SCRIPT_DIR/env.sh"
source "$SCRIPT_DIR/env_lean.sh"
source "$SCRIPT_DIR/phase0a_guard.sh"

PIN_CFD_LEAN="ae3143357c1dcd554c7ce694e6f582c64d1b3b1d"
PIN_MATHLIB_436="fc4f59e577feb1a4956671bc04ac18aaaf8cd842"
CFD_LEAN_SRC="/media/rausa/4TB/SU2_Versions/CFD_Lean"
ANTT_DIR="$REPO_ROOT/rattle/antt"
CO="$TOOLCHAIN_DIR/cfd_lean_route_b"
WORK_RUNSH="$TOOLCHAIN_DIR/work_0a2_b_runsh_check"
if [ "$MODE" = "--compat" ]; then
  WORK="$TOOLCHAIN_DIR/work_0a2_b_compat"
else
  WORK="$TOOLCHAIN_DIR/work_0a2_b_prog"
fi

GUARD_DIRS=("$CO" "$WORK" "$WORK_RUNSH" "$TOOLCHAIN_DIR/translator_copy" "$TOOLCHAIN_DIR/tr-target")
phase0a_guard "${GUARD_DIRS[@]}"

free_bytes() {
  df -B1 --output=avail "$1" | tail -n 1 | tr -dc '0-9'
}

FREE_4TB_START="$(free_bytes /media/rausa/4TB)"
FREE_SSD_START="$(free_bytes /media/rausa/cfdrattle_tc)"

# 1. Clone unmodified CFD_Lean at pin ae314335 if missing
if [ ! -d "$CO/.git" ]; then
  git clone --no-checkout "$CFD_LEAN_SRC" "$CO"
  git -C "$CO" checkout --detach "$PIN_CFD_LEAN"
fi

# Verify clone HEAD and clean working tree
ACTUAL_HEAD="$(git -C "$CO" rev-parse HEAD)"
if [ "$ACTUAL_HEAD" != "$PIN_CFD_LEAN" ]; then
  echo "ERROR: $CO HEAD is $ACTUAL_HEAD, expected $PIN_CFD_LEAN" >&2
  exit 1
fi
DIRTY="$(git -C "$CO" status --porcelain)"
if [ -n "$DIRTY" ]; then
  echo "ERROR: $CO working tree is not clean:" >&2
  echo "$DIRTY" >&2
  exit 1
fi

# 2. Ensure Lean 4.36.0 is installed inside $ELAN_HOME
if [ ! -d "$TOOLCHAIN_DIR/elan/toolchains/leanprover--lean4---v4.36.0" ]; then
  phase0a_guard "${GUARD_DIRS[@]}"
  elan toolchain install leanprover/lean4:v4.36.0
fi

LEAN_VER="$(cd "$CO" && lean --version)"
case "$LEAN_VER" in
  *"version 4.36.0,"*) ;;
  *) echo "ERROR: unexpected Lean version in $CO: $LEAN_VER" >&2; exit 1 ;;
esac
LEAN_PREFIX="$(cd "$CO" && lean --print-prefix)"
LEAN_PREFIX_REAL="$(realpath "$LEAN_PREFIX")"
ELAN_REAL="$(realpath "$TOOLCHAIN_DIR/elan")"
case "$LEAN_PREFIX_REAL" in
  "$ELAN_REAL"/*) ;;
  *) echo "ERROR: lean --print-prefix ($LEAN_PREFIX_REAL) is outside $ELAN_REAL" >&2; exit 1 ;;
esac

# 3. Fetch Mathlib cache if needed and verify Mathlib revision fc4f59e5
if [ ! -d "$CO/.lake/packages/mathlib/.git" ]; then
  phase0a_guard "${GUARD_DIRS[@]}"
  (cd "$CO" && lake exe cache get)
fi
MATHLIB_HEAD="$(git -C "$CO/.lake/packages/mathlib" rev-parse HEAD)"
if [ "$MATHLIB_HEAD" != "$PIN_MATHLIB_436" ]; then
  echo "ERROR: Route (b) Mathlib HEAD is $MATHLIB_HEAD, expected $PIN_MATHLIB_436" >&2
  exit 1
fi
echo "ROUTE_B_INFO[$MODE]: head=$ACTUAL_HEAD mathlib=$MATHLIB_HEAD lean='$LEAN_VER'"

# 4. Build required CFD_Lean modules
phase0a_guard "${GUARD_DIRS[@]}"
T0="$(date +%s)"
if [ "$MODE" = "--compat" ]; then
  (cd "$CO" && lake build CFDLean.Schemes.Burgers.Rusanov)
else
  (cd "$CO" && lake build \
    CFDLean.Physics.Burgers.Flux \
    CFDLean.Schemes.Burgers.Rusanov \
    CFDLean.Discrete.Periodic.Rusanov \
    CFDLean.Schemes.Burgers.RusanovStability \
    CFDLean.Physics.Euler.State \
    CFDLean.Physics.Euler.PhysicalFlux \
    CFDLean.Schemes.Euler.FV1DPositivity)
fi
T1="$(date +%s)"
echo "METRIC[route_b_lake_build_${MODE#--}]: elapsed=$((T1 - T0))s"

# 5. Verify unmodified upstream run.sh rejects Lean 4.36.0 with exit 2 and 'this needs Lean 4.35.0'
rm -rf "$WORK_RUNSH"
RUNSH_OUT=""
RUNSH_RC=0
RUNSH_OUT="$(ANTT="$ANTT_DIR" bash "$ANTT_DIR/mathlib/tools/run.sh" small "$CO" "$WORK_RUNSH" 2>&1)" || RUNSH_RC=$?
rm -rf "$WORK_RUNSH"
if [ "$RUNSH_RC" -ne 2 ] || ! printf '%s\n' "$RUNSH_OUT" | grep -Fq "this needs Lean 4.35.0"; then
  echo "ERROR: expected upstream run.sh to exit 2 with 'this needs Lean 4.35.0', got rc=$RUNSH_RC:" >&2
  echo "$RUNSH_OUT" >&2
  exit 1
fi
echo "ROUTE_B_UPSTREAM_RUNSH_REJECTION=OK (rc=2, matched 'this needs Lean 4.35.0')"

# 6. Run selective translation via scripts/phase0a_translate.sh
phase0a_guard "${GUARD_DIRS[@]}"
if [ "$MODE" = "--compat" ]; then
  bash "$SCRIPT_DIR/phase0a_translate.sh" "$CO" "$WORK" \
    --imports CFDLean.Schemes.Burgers.Rusanov \
    --roots CFDLean.Burgers.Rusanov.consistent
else
  IMPORTS="CFDLean.Physics.Burgers.Flux,CFDLean.Schemes.Burgers.Rusanov,CFDLean.Discrete.Periodic.Rusanov,CFDLean.Schemes.Burgers.RusanovStability,CFDLean.Physics.Euler.State,CFDLean.Physics.Euler.PhysicalFlux,CFDLean.Schemes.Euler.FV1DPositivity"
  ROOTS="CFDLean.Burgers.physicalFlux,CFDLean.Burgers.Rusanov.consistent,CFDLean.FV1D.face_self,CFDLean.FV1D.step_constant,CFDLean.FV1D.step_sum,CFDLean.Burgers.Rusanov.step_bounds,CFDLean.physicalFlux,CFDLean.Euler1D.step_admissible"
  bash "$SCRIPT_DIR/phase0a_translate.sh" "$CO" "$WORK" \
    --imports "$IMPORTS" \
    --roots "$ROOTS" \
    --check-conservative
fi

phase0a_guard "${GUARD_DIRS[@]}"
FREE_4TB_END="$(free_bytes /media/rausa/4TB)"
FREE_SSD_END="$(free_bytes /media/rausa/cfdrattle_tc)"
CO_BYTES="$(du -sb "$CO" | awk '{print $1}')"
echo "ROUTE_B_DISK_BYTES[$MODE]: co=$CO_BYTES free_4tb_start=$FREE_4TB_START free_4tb_end=$FREE_4TB_END free_ssd_start=$FREE_SSD_START free_ssd_end=$FREE_SSD_END"
echo "ROUTE_B_STATUS[${MODE#--}]=PASS"
