#!/usr/bin/env bash
# Phase 0A.1 end-to-end script: preparation, run.sh small, checks, and metrics.
# Expected invocation:
#   env -u TR_SIGS JOBS=2 CARGO_BUILD_JOBS=2 timeout -k 30 43200 taskset -c 0,1 bash scripts/phase0a_small.sh
set -euo pipefail

REPO_ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
cd "$REPO_ROOT"

source "$REPO_ROOT/scripts/env_lean.sh"
source "$REPO_ROOT/scripts/phase0a_guard.sh"

MATHLIB_PIN="56a005855ea17e0b0958f73ec801ae140b0a1679"
SMALL_DIR="$TOOLCHAIN_DIR/lean435_small"
WORK_DIR="$TOOLCHAIN_DIR/work_0a1"
ANTT_TARGET="$TOOLCHAIN_DIR/antt-target"

avail_bytes() {
  df -B1 --output=avail "$1" | tail -n 1 | tr -dc '0-9'
}

START_BYTES_4TB="$(avail_bytes /media/rausa/4TB)"
START_BYTES_SSD="unmounted"
if mountpoint -q /media/rausa/cfdrattle_tc; then
  START_BYTES_SSD="$(avail_bytes /media/rausa/cfdrattle_tc)"
fi
echo "=== 0A-1 start: free_bytes_4tb=$START_BYTES_4TB free_bytes_ssd=$START_BYTES_SSD ==="

# 1. Build antt-core (if absent) and link antt + antt-core into .toolchain/bin/
phase0a_guard
T0="$(date +%s)"
if [ ! -x "$ANTT_TARGET/release/antt-core" ]; then
  echo "=== Building antt-core into $ANTT_TARGET ==="
  (cd "$REPO_ROOT/rattle/antt" && cargo build --release --target-dir "$ANTT_TARGET" -p antt-core)
fi
if [ ! -x "$REPO_ROOT/rattle/rattle/build/cargo/release/antt" ]; then
  echo "ERROR: missing bootstrapped antt at rattle/rattle/build/cargo/release/antt" >&2
  exit 1
fi
ln -sf "$REPO_ROOT/rattle/rattle/build/cargo/release/antt" "$TOOLCHAIN_DIR/bin/antt"
ln -sf "$ANTT_TARGET/release/antt-core" "$TOOLCHAIN_DIR/bin/antt-core"

if [ -e "$REPO_ROOT/rattle/antt/target/release/antt" ] || [ -e "$REPO_ROOT/rattle/antt/target/release/antt-core" ]; then
  echo "ERROR: shadowing binary found in rattle/antt/target/release/" >&2
  exit 1
fi
ANTT_PATH="$(command -v antt)"
ANTT_CORE_PATH="$(command -v antt-core)"
if [ "$ANTT_PATH" != "$TOOLCHAIN_DIR/bin/antt" ] || [ "$ANTT_CORE_PATH" != "$TOOLCHAIN_DIR/bin/antt-core" ]; then
  echo "ERROR: unexpected binary paths: antt=$ANTT_PATH antt-core=$ANTT_CORE_PATH" >&2
  exit 1
fi
"$TOOLCHAIN_DIR/bin/antt" --version
T_ANTT="$(($(date +%s) - T0))"

# 2. Install elan into $ELAN_HOME (without touching ~/.profile or ~/.bashrc) and Lean 4.35.0
phase0a_guard
T0="$(date +%s)"
if [ ! -x "$ELAN_HOME/bin/elan" ]; then
  echo "=== Installing elan into $ELAN_HOME ==="
  curl -sSf https://elan.lean-lang.org/elan-init.sh -o "$TMPDIR/elan-init.sh"
  bash "$TMPDIR/elan-init.sh" -y --no-modify-path --default-toolchain none
fi
if [ ! -d "$ELAN_HOME/toolchains/leanprover--lean4---v4.35.0" ]; then
  echo "=== Installing leanprover/lean4:v4.35.0 into $ELAN_HOME ==="
  "$ELAN_HOME/bin/elan" toolchain install leanprover/lean4:v4.35.0
fi
T_ELAN="$(($(date +%s) - T0))"

# 3. Prepare .toolchain/lean435_small pinned to Lean 4.35.0 + Mathlib 56a00585
phase0a_guard
T0="$(date +%s)"
mkdir -p "$SMALL_DIR"
cat > "$SMALL_DIR/lean-toolchain" <<'EOF'
leanprover/lean4:v4.35.0
EOF
cat > "$SMALL_DIR/lakefile.toml" <<EOF
name = "small"
defaultTargets = ["Small"]

[[require]]
name = "mathlib"
git = "https://github.com/leanprover-community/mathlib4.git"
rev = "$MATHLIB_PIN"

[[lean_lib]]
name = "Small"
EOF
cat > "$SMALL_DIR/Small.lean" <<'EOF'
import Mathlib.Order.Lattice
import Mathlib.Algebra.Ring.Defs
EOF

(
  cd "$SMALL_DIR"
  if [ ! -d ".lake/packages/mathlib" ]; then
    lake update
  fi
  lake exe cache get
)
T_MATHLIB="$(($(date +%s) - T0))"

# Verify pinned Mathlib commit, clean working tree, Lean version and prefix
MATHLIB_REV="$(git -C "$SMALL_DIR/.lake/packages/mathlib" rev-parse HEAD)"
if [ "$MATHLIB_REV" != "$MATHLIB_PIN" ]; then
  echo "ERROR: Mathlib HEAD ($MATHLIB_REV) != $MATHLIB_PIN" >&2
  exit 1
fi
MATHLIB_DIRTY="$(git -C "$SMALL_DIR/.lake/packages/mathlib" status --porcelain)"
if [ -n "$MATHLIB_DIRTY" ]; then
  echo "ERROR: Mathlib checkout is dirty: $MATHLIB_DIRTY" >&2
  exit 1
fi
LEAN_VER="$(cd "$SMALL_DIR" && lean --version)"
case "$LEAN_VER" in
  *"version 4.35.0,"*) ;;
  *)
    echo "ERROR: unexpected lean version: $LEAN_VER" >&2
    exit 1
    ;;
esac
LEAN_PREF="$(realpath "$(cd "$SMALL_DIR" && lean --print-prefix)")"
ELAN_REAL="$(realpath "$ELAN_HOME")"
case "$LEAN_PREF" in
  "$ELAN_REAL/"*) ;;
  *)
    echo "ERROR: lean prefix ($LEAN_PREF) is outside $ELAN_REAL" >&2
    exit 1
    ;;
esac

# 4. Build Small
phase0a_guard
T0="$(date +%s)"
(cd "$SMALL_DIR" && lake build Small)
T_BUILD="$(($(date +%s) - T0))"

# 5. Clean work_0a1 and verify unshadowed LEAN_PATH before run.sh small
phase0a_guard
rm -rf "$WORK_DIR"
SMALL_LIB="$SMALL_DIR/.lake/build/lib/lean"
if [ -d "$SMALL_LIB" ]; then
  EXTRA_MODS="$(find "$SMALL_LIB" -mindepth 1 \
    ! \( -type f \( -name 'Small.olean' -o -name 'Small.olean.hash' -o -name 'Small.ilean' -o -name 'Small.ilean.hash' -o -name 'Small.trace' \) \))"
  if [ -n "$EXTRA_MODS" ]; then
    echo "ERROR: unexpected modules or files in $SMALL_LIB: $EXTRA_MODS" >&2
    exit 1
  fi
fi

# 6. Execute run.sh small with /usr/bin/time -v and always print log
T0="$(date +%s)"
RUN_LOG="$TMPDIR/work_0a1_run.log"
TIME_LOG="$TMPDIR/work_0a1_time.log"
set +e
/usr/bin/time -v -o "$TIME_LOG" env ANTT="$REPO_ROOT/rattle/antt" \
  bash "$REPO_ROOT/rattle/antt/mathlib/tools/run.sh" small "$SMALL_DIR" "$WORK_DIR" > "$RUN_LOG" 2>&1
RUN_RC=$?
set -e
T_RUN="$(($(date +%s) - T0))"
cat "$RUN_LOG"
if [ "$RUN_RC" -ne 0 ]; then
  echo "ERROR: run.sh small failed with exit code $RUN_RC" >&2
  cat "$TIME_LOG" >&2 || true
  exit "$RUN_RC"
fi
grep -q '^PASSED:' "$RUN_LOG" || {
  echo "ERROR: missing PASSED: line in run.sh small output" >&2
  exit 1
}

# 7. Axiom verification
AX_FILE="$WORK_DIR/statements/axioms.txt"
if [ ! -s "$AX_FILE" ]; then
  echo "ERROR: missing or empty $AX_FILE" >&2
  exit 1
fi
python3 - "$AX_FILE" <<'PY'
import re, sys
allowed = {"Prim.Axiom.ac", "Prim.Axiom.lem", "ml.Base.Choice.eps"}
found = []
for line in open(sys.argv[1], encoding="utf-8"):
    if line.startswith("axiom "):
        m = re.match(r'^axiom\s+"([^"]+)"', line)
        if not m:
            sys.exit(f"ERROR: unparseable axiom line: {line!r}")
        found.append(m.group(1))
if not found:
    sys.exit("ERROR: no axiom declarations found in axioms.txt")
bad = [a for a in found if a not in allowed]
if bad:
    sys.exit(f"ERROR: disallowed axioms: {bad}")
print("Axioms verified:", sorted(set(found)))
PY

# 8. Final guard and metrics
phase0a_guard
END_BYTES_4TB="$(avail_bytes /media/rausa/4TB)"
END_BYTES_SSD="unmounted"
if mountpoint -q /media/rausa/cfdrattle_tc; then
  END_BYTES_SSD="$(avail_bytes /media/rausa/cfdrattle_tc)"
fi
PEAK_RSS="$(grep 'Maximum resident set size' "$TIME_LOG" | awk '{print $NF}')"
echo "=== 0A-1 metrics ==="
echo "step_times_s: antt=$T_ANTT elan=$T_ELAN mathlib=$T_MATHLIB build=$T_BUILD run_small=$T_RUN"
echo "peak_individual_rss_kbytes: ${PEAK_RSS:-unknown}"
echo "du_bytes:"
du -sb "$ELAN_HOME" "$XDG_CACHE_HOME" "$SMALL_DIR" "$WORK_DIR"
echo "free_bytes_4tb: start=$START_BYTES_4TB end=$END_BYTES_4TB"
echo "free_bytes_ssd: start=$START_BYTES_SSD end=$END_BYTES_SSD"
