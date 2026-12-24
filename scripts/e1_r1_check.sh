#!/usr/bin/env bash
# Phase 1A Risk 1 (E1-R1): Verify 80-cell periodic array loop (no manual unrolling),
# exact BUILD.bazel flags (o3 = True, fallback = False), zero-axiom whole-program
# verdict, and controlled negative test (79 -> 78).
set -euo pipefail

WARM=0
while [ $# -gt 0 ]; do
  case "$1" in
    --warm) WARM=1; shift ;;
    *) echo "Usage: $0 [--warm]" >&2; exit 2 ;;
  esac
done

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
REPO_ROOT="$(cd "$SCRIPT_DIR/.." && pwd)"
cd "$REPO_ROOT"

source "$SCRIPT_DIR/env.sh"
source "$SCRIPT_DIR/phase0a_guard.sh"

free_bytes() {
  df -B1 --output=avail "$1" | tail -n 1 | tr -dc '0-9'
}

GUARD_DIRS=("$TOOLCHAIN_DIR/bazel-cache")
phase0a_guard "${GUARD_DIRS[@]}"
FREE_4TB_START="$(free_bytes /media/rausa/4TB)"
FREE_SSD_START="$(free_bytes /media/rausa/cfdrattle_tc)"

# 1. Exact euler1d/BUILD.bazel verification (o3 = True, fallback = False, no axioms, no proved = False)
diff -u - "$REPO_ROOT/euler1d/BUILD.bazel" <<'EOF'
load("@rattle//bazel:rules.bzl", "rattle_binary")

rattle_binary(
    name = "euler1d_loop_smoke",
    fallback = False,
    o3 = True,
    deps = [
        "@rattle//library/std",
    ],
)

rattle_binary(
    name = "euler1d_loop_smoke.bad_index",
    fallback = False,
    o3 = True,
    proofs = [
        "proofs/Invariants.antt",
        "proofs/Lib.antt",
    ],
    root = "bad_index/main.rt",
    specs = [
        "specs/Lib.antt",
    ],
    srcs = [
        "bad_index/main.rt",
    ],
    deps = [
        "@rattle//library/std",
    ],
)
EOF
echo "BUILD_BAZEL_OK=PASS"

# 2. Source & invariant structural checks (ignoring comment lines)
python3 - "$REPO_ROOT/euler1d/src/main.rt" "$REPO_ROOT/euler1d/proofs/Invariants.antt" <<'PY'
import re, sys
from pathlib import Path

src_lines = [l for l in Path(sys.argv[1]).read_text("utf-8").splitlines() if not l.lstrip().startswith("//")]
src = "\n".join(src_lines)

for_loops = re.findall(r'\bfor\b.*', src)
if len(for_loops) != 1 or "for i in 0..80" not in for_loops[0]:
    raise SystemExit(f"ERROR: expected exactly one 'for i in 0..80' loop, found: {for_loops}")

required_patterns = [
    (r'#\[total\]\s+pub fn periodic_shift\(src: &\[f64; 80\]\) -> \[f64; 80\]', "total periodic_shift"),
    (r'ensures \{ specs\.PeriodicShiftSpec src\.now result \}', "PeriodicShiftSpec ensures"),
    (r'#\[total\]\s+pub fn init_array\(\) -> \[f64; 80\]', "total init_array"),
    (r'ensures \{ specs\.InitArraySpec result \}', "InitArraySpec ensures"),
    (r'#\[total\]\s+pub fn main\(\) -> u8', "total main"),
    (r'ensures \{ result ≡ 0 \}', "main ensures result == 0"),
    (r'let u = init_array\(\);', "main calls init_array()"),
    (r'let v = periodic_shift\(&u\);', "main calls periodic_shift(&u)"),
]
for pat, label in required_patterns:
    if not re.search(pat, src):
        raise SystemExit(f"ERROR: missing required pattern ({label}) in euler1d/src/main.rt")

inv = Path(sys.argv[2]).read_text("utf-8")
if "abbrev pub periodic_shift : given.periodic_shift-given" not in inv or "loop-i =" not in inv:
    raise SystemExit("ERROR: missing periodic_shift loop-i invariant in euler1d/proofs/Invariants.antt")
print("SOURCE_AND_INVARIANT_OK=PASS")
PY

# 3. Verify exact diff between src/main.rt and bad_index/main.rt is solely 79 -> 78
DIFF_OUT="$(diff -u "$REPO_ROOT/euler1d/src/main.rt" "$REPO_ROOT/euler1d/bad_index/main.rt" || true)"
DIFF_BODY="$(printf '%s\n' "$DIFF_OUT" | grep -E '^[+-]' | grep -Ev '^(\+\+\+|---)' || true)"
EXPECTED_DIFF="$(cat <<'DIFFEOF'
-        let left = if i == 0 { 79 } else { i - 1 };
+        let left = if i == 0 { 78 } else { i - 1 };
DIFFEOF
)"
if [ "$DIFF_BODY" != "$EXPECTED_DIFF" ]; then
  echo "ERROR: unexpected diff between src/main.rt and bad_index/main.rt:" >&2
  echo "$DIFF_OUT" >&2
  exit 1
fi
echo "NEGATIVE_DIFF_OK=PASS"

# 4. Positive verified build with RSS sampler (every 10s)
phase0a_guard "${GUARD_DIRS[@]}"
RSS_FILE="$(mktemp)"
SAMPLER_PID=""
cleanup() {
  if [ -n "${SAMPLER_PID:-}" ]; then
    kill "$SAMPLER_PID" 2>/dev/null || true
    wait "$SAMPLER_PID" 2>/dev/null || true
  fi
  rm -f "$RSS_FILE"
}
trap cleanup EXIT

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

VB_ARGS=()
if [ "$WARM" -eq 1 ]; then
  VB_ARGS=(--warm)
fi

T0="$(date +%s)"
bash "$SCRIPT_DIR/verified_build.sh" "${VB_ARGS[@]}" \
  //euler1d:euler1d_loop_smoke euler1d/euler1d_loop_smoke
T1="$(date +%s)"

kill "$SAMPLER_PID" 2>/dev/null || true
wait "$SAMPLER_PID" 2>/dev/null || true
SAMPLER_PID=""
PEAK_RSS_KB="$(cat "$RSS_FILE" 2>/dev/null || echo 0)"
echo "METRIC[euler1d_loop_smoke_build]: elapsed=$((T1 - T0))s peak_combined_rss_kb=${PEAK_RSS_KB}"

# 5. Controlled negative test: //euler1d:euler1d_loop_smoke.bad_index
phase0a_guard "${GUARD_DIRS[@]}"
NEG_LOG="$(mktemp)"
NEG_RC=0
taskset -c 0,1 bazel --nohome_rc --nosystem_rc build \
  --disk_cache= --remote_cache= --define checked=off --lockfile_mode=off \
  //euler1d:euler1d_loop_smoke.bad_index > "$NEG_LOG" 2>&1 || NEG_RC=$?
if [ "$NEG_RC" -eq 0 ]; then
  rm -f "$NEG_LOG"
  echo "ERROR: negative test euler1d_loop_smoke.bad_index unexpectedly passed" >&2
  exit 1
fi
NEG_LINE="$(grep -Fn '(periodic_left-eq known.loop-i.i).0' "$REPO_ROOT/euler1d/proofs/Lib.antt" | head -n 1 | cut -d: -f1)"
if [ -z "$NEG_LINE" ]; then
  rm -f "$NEG_LOG"
  echo "ERROR: could not locate periodic_left-eq line in euler1d/proofs/Lib.antt" >&2
  exit 1
fi
if ! grep -Fq "euler1d/proofs/Lib.antt:${NEG_LINE}" "$NEG_LOG" \
   || ! grep -Fq 'known.if-i-eq0.left ≡ periodic_left known.loop-i.i' "$NEG_LOG" \
   || ! grep -Fq '`78`' "$NEG_LOG"; then
  tail -n 40 "$NEG_LOG" >&2
  rm -f "$NEG_LOG"
  echo "ERROR: negative test did not fail with expected periodic_shift proof error at Lib.antt:${NEG_LINE}" >&2
  exit 1
fi
echo "NEGATIVE_TEST[bad_index]=PASS (rc=$NEG_RC, matched euler1d/proofs/Lib.antt:${NEG_LINE} + counterexample 78 != 79)"
grep -E "euler1d/proofs/Lib.antt:${NEG_LINE}|known\.if-i-eq0\.left ≡ periodic_left" "$NEG_LOG" | head -n 4
rm -f "$NEG_LOG"

phase0a_guard "${GUARD_DIRS[@]}"
FREE_4TB_END="$(free_bytes /media/rausa/4TB)"
FREE_SSD_END="$(free_bytes /media/rausa/cfdrattle_tc)"
echo "E1_R1_DISK: free_4tb_start=$FREE_4TB_START free_4tb_end=$FREE_4TB_END free_ssd_start=$FREE_SSD_START free_ssd_end=$FREE_SSD_END"
echo "E1_R1_STATUS=PASS"
