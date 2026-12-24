#!/usr/bin/env bash
# Phase 1A Risk 2 (E1-R2): verified f64 sound-speed kernel sqrt(gamma * p / rho),
# exact-real formula with witness, zero-axiom whole-program verdict, negative test (p = -8).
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

# A JAVA_HOME under /home makes Bazel link it into its cache, which phase0a_guard rejects.
unset JAVA_HOME
source "$SCRIPT_DIR/env.sh"
source "$SCRIPT_DIR/phase0a_guard.sh"

free_bytes() { df -B1 --output=avail "$1" | tail -n 1 | tr -dc '0-9'; }

PKG="euler1d/sound_speed"
GUARD_DIRS=("$TOOLCHAIN_DIR/bazel-cache")
NEG_LOG="$(mktemp)"; RSS_FILE="$(mktemp)"; SAMPLER_PID=""
stop_sampler() {
  if [ -n "$SAMPLER_PID" ]; then
    kill "$SAMPLER_PID" 2>/dev/null || true
    wait "$SAMPLER_PID" 2>/dev/null || true
    SAMPLER_PID=""
  fi
}
trap 'stop_sampler; rm -f "$NEG_LOG" "$RSS_FILE"' EXIT

FREE_4TB_START="$(free_bytes /media/rausa/4TB)"
FREE_SSD_START="$(free_bytes /media/rausa/cfdrattle_tc)"

# 1. Exact BUILD.bazel (o3 = True, fallback = False, no axioms, no proved = False)
diff -u - "$PKG/BUILD.bazel" <<'EOF'
load("@rattle//bazel:rules.bzl", "rattle_binary")

rattle_binary(
    name = "sound_speed_smoke",
    fallback = False,
    o3 = True,
    deps = ["@rattle//library/std"],
)

rattle_binary(
    name = "sound_speed_smoke.bad_domain",
    fallback = False,
    o3 = True,
    proofs = ["proofs/Lib.antt"],
    root = "bad_domain/main.rt",
    specs = ["specs/Lib.antt"],
    srcs = ["bad_domain/main.rt"],
    deps = ["@rattle//library/std"],
)
EOF
echo "BUILD_BAZEL_OK=PASS"

# 2. Full contracts, definitions and witness statement, without comment lines, whitespace normalized
python3 - "$PKG" <<'PY'
import sys
from pathlib import Path

root = Path(sys.argv[1])

def text(name, comment):
    lines = (root / name).read_text("utf-8").splitlines()
    return " ".join(" ".join(l for l in lines if not l.lstrip().startswith(comment)).split())

def need(name, comment, pieces):
    body = text(name, comment)
    for label, piece in pieces.items():
        want = " ".join(piece.split())
        if body.count(want) != 1:
            raise SystemExit(f"ERROR: {root/name}: expected exactly one: {label}")

need("src/main.rt", "//", {
    "sound_speed_f64": """
        #[total] pub fn sound_speed_f64(gamma: f64, p: f64, rho: f64) -> f64
        requires { specs.SoundSpeedDomain gamma p rho }
        ensures { IsFinite result × (result ≡ specs.sound_speed_ieee gamma p rho)
                  × Real.◌≤◌ Real.𝟘 (real result) }
        { ((gamma * p) / rho).sqrt() }""",
    "main": """
        #[total] pub fn main() -> u8 ensures { result ≡ 0 }
        { let c = sound_speed_f64(2.0, 8.0, 4.0); if c == 2.0 { 0 } else { 1 } }""",
})
need("specs/Lib.antt", "--", {
    "SoundSpeedDomain": """
        abbrev pub SoundSpeedDomain : Float → Float → Float → Type 0
        SoundSpeedDomain gamma p rho =
          (IsFinite gamma × IsFinite p × IsFinite rho)
          × (Real.◌<◌ (Real.whole 1) (real gamma) × Real.◌≤◌ (real gamma) (Real.whole 16))
          × (Real.◌≤◌ (Real.rat (1 // 1048576)) (real p) × Real.◌≤◌ (real p) (Real.whole 1048576))
          × (Real.◌≤◌ (Real.rat (1 // 1048576)) (real rho) × Real.◌≤◌ (real rho) (Real.whole 1048576))
        abbrev pub sound_speed_ieee""",
    "sound_speed_ieee": """
        abbrev pub sound_speed_ieee : Float → Float → Float → Float
        sound_speed_ieee gamma p rho =
          Ieee.sqrt binary64 (Ieee.div binary64 (Ieee.mul binary64 gamma p) rho)
        abbrev pub sound_speed_real""",
    "sound_speed_real": """
        abbrev pub sound_speed_real : (gamma p rho : ℝ) → Real.◌<◌ Real.𝟘 rho → ℝ
        sound_speed_real gamma p rho rho_pos =
          sqrt (Real.◌*◌ (Real.◌*◌ gamma p) (Real.inv rho (inr rho_pos)))""",
})
need("proofs/Lib.antt", "--", {
    "sound_speed_real_2_8_4": """
        pub sound_speed_real_2_8_4 : (h : Real.◌<◌ Real.𝟘 (Real.whole 4))
        → sound_speed_real (Real.whole 2) (Real.whole 8) (Real.whole 4) h ≡ Real.whole 2
        sound_speed_real_2_8_4 h =""",
})
print("CONTRACTS_AND_SPECS_OK=PASS")
PY

# 3. The negative source differs only in the sign of the pressure
DIFF_BODY="$(diff "$PKG/src/main.rt" "$PKG/bad_domain/main.rt" | grep '^[<>]' || true)"
EXPECTED_DIFF='<     let c = sound_speed_f64(2.0, 8.0, 4.0);
>     let c = sound_speed_f64(2.0, -8.0, 4.0);'
if [ "$DIFF_BODY" != "$EXPECTED_DIFF" ]; then
  echo "ERROR: unexpected diff between src/main.rt and bad_domain/main.rt: $DIFF_BODY" >&2
  exit 1
fi
echo "NEGATIVE_DIFF_OK=PASS"

# 4. Positive verified build, with an RSS sample every 10 s
phase0a_guard "${GUARD_DIRS[@]}"
echo 0 > "$RSS_FILE"
(
  max_kb=0
  while true; do
    cur_kb="$(ps -eo comm=,rss= | awk '$1 ~ /^(java|bazel|rattle|antt)/ {s+=$2} END {print s+0}')"
    if [ "$cur_kb" -gt "$max_kb" ]; then max_kb="$cur_kb"; echo "$max_kb" > "$RSS_FILE"; fi
    sleep 10
  done
) &
SAMPLER_PID=$!
VB_ARGS=()
if [ "$WARM" -eq 1 ]; then VB_ARGS=(--warm); fi
T0="$(date +%s)"
bash "$SCRIPT_DIR/verified_build.sh" "${VB_ARGS[@]}" \
  "//$PKG:sound_speed_smoke" "$PKG/sound_speed_smoke"
T1="$(date +%s)"
stop_sampler
echo "VERDICT_AND_ZERO_AXIOMS_OK=PASS"
echo "METRIC[sound_speed_smoke_build]: elapsed=$((T1 - T0))s peak_combined_rss_kb=$(cat "$RSS_FILE")"

# 5. Negative test: must fail in proof checking, on the 2^-20 ≤ p step of main's precondition
phase0a_guard "${GUARD_DIRS[@]}"
NEG_LINE="$(awk '
  /^main-sound_speed_f64-c-requires _ =/ { inside = 1 }
  inside && /-- 2\^-20 ≤ p,/ { print NR + 1; exit }' "$PKG/proofs/Lib.antt")"
if [ -z "$NEG_LINE" ]; then
  echo "ERROR: could not locate the pressure bound in main-sound_speed_f64-c-requires" >&2
  exit 1
fi
NEG_RC=0
taskset -c 0,1 bazel --nohome_rc --nosystem_rc build \
  --disk_cache= --remote_cache= --define checked=off --lockfile_mode=off \
  "//$PKG:sound_speed_smoke.bad_domain" > "$NEG_LOG" 2>&1 || NEG_RC=$?
if [ "$NEG_RC" -eq 0 ]; then
  echo "ERROR: negative test sound_speed_smoke.bad_domain unexpectedly passed" >&2
  exit 1
fi
# `NotByTheseFacts` is what the order solver returns when the facts do not give the bound.
if ! grep -Fq "Checking the theorem of //$PKG:sound_speed_smoke.bad_domain failed" "$NEG_LOG" \
   || ! grep -Fq "$PKG/proofs/Lib.antt:${NEG_LINE}:" "$NEG_LOG" \
   || ! grep -Fq 'expected type `NotByTheseFacts`' "$NEG_LOG" \
   || ! grep -Fxq 'found 1 error' "$NEG_LOG"; then
  tail -n 40 "$NEG_LOG" >&2
  echo "ERROR: negative test did not fail with the expected proof error at Lib.antt:${NEG_LINE}" >&2
  exit 1
fi
echo "NEGATIVE_TEST[bad_domain]=PASS (rc=$NEG_RC, proofs/Lib.antt:${NEG_LINE})"
grep -E "expected type \`NotByTheseFacts\`|proofs/Lib.antt:${NEG_LINE}:|^found" "$NEG_LOG"

phase0a_guard "${GUARD_DIRS[@]}"
echo "E1_R2_DISK: free_4tb_start=$FREE_4TB_START free_4tb_end=$(free_bytes /media/rausa/4TB) free_ssd_start=$FREE_SSD_START free_ssd_end=$(free_bytes /media/rausa/cfdrattle_tc)"
echo "E1_R2_STATUS=PASS"
