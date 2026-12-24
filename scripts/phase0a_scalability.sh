#!/usr/bin/env bash
# Phase 0A.5: Progressive CFD_Lean (ae314335) scalability sweep, incremental
# edit timing, total disk breakdown, bridge effort, and fixed-rule architecture
# evaluation against PROPOSAL.md §5 pre-measurement thresholds.
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
REPO_ROOT="$(cd "$SCRIPT_DIR/.." && pwd)"
cd "$REPO_ROOT"

source "$SCRIPT_DIR/env.sh"
source "$SCRIPT_DIR/env_lean.sh"
source "$SCRIPT_DIR/phase0a_guard.sh"

PIN_SHA="ae3143357c1dcd554c7ce694e6f582c64d1b3b1d"
CO="$TOOLCHAIN_DIR/cfd_lean_route_b"
INC_DIR="$TOOLCHAIN_DIR/work_0a5_inc"
GEN_DIR="$REPO_ROOT/phase0a/rattle_bridge_smoke/generated"

free_bytes() {
  df -B1 --output=avail "$1" | tail -n 1 | tr -dc '0-9'
}

GUARD_BASE=("$CO" "$TOOLCHAIN_DIR/elan" "$TOOLCHAIN_DIR/cache" "$TOOLCHAIN_DIR/lake-cache")
phase0a_guard "${GUARD_BASE[@]}"

FREE_4TB_START="$(free_bytes /media/rausa/4TB)"
FREE_SSD_START="$(free_bytes /media/rausa/cfdrattle_tc)"

# 1. Verify CFD_Lean checkout at pinned ae314335 and clean state
if [ ! -d "$CO/.git" ]; then
  echo "ERROR: $CO is missing; run scripts/phase0a_route_b.sh first" >&2
  exit 1
fi
ACTUAL_SHA="$(git -C "$CO" rev-parse HEAD)"
if [ "$ACTUAL_SHA" != "$PIN_SHA" ]; then
  echo "ERROR: $CO HEAD is $ACTUAL_SHA, expected $PIN_SHA" >&2
  exit 1
fi
if [ -n "$(git -C "$CO" status --porcelain)" ]; then
  echo "ERROR: $CO has uncommitted changes" >&2
  exit 1
fi
LEAN_PREFIX="$(cd "$CO" && realpath "$(lean --print-prefix)")"
ELAN_REAL="$(realpath "$TOOLCHAIN_DIR/elan")"
case "$LEAN_PREFIX" in
  "$ELAN_REAL"/*) ;;
  *) echo "ERROR: lean --print-prefix ($LEAN_PREFIX) is outside $ELAN_REAL" >&2; exit 1 ;;
esac
echo "CHECKOUT_OK: $CO @ $ACTUAL_SHA (lean_prefix=$LEAN_PREFIX)"

# 2. Build all 7 tier modules in CFD_Lean
TIER_MODS=(
  "CFDLean.Schemes.Burgers.RusanovStability"
  "CFDLean.Schemes.Euler.FV1DPositivity"
  "CFDLean.Schemes.Burgers.RusanovSSP"
  "CFDLean.Exec.FV.Contracts.Blocks.Extension.HLL"
  "CFDLean.Schemes.Burgers.RusanovLimiters"
  "CFDLean.Schemes.FixedMeshEuler"
  "CFDLean.Exec.E1.Binary64"
)

phase0a_guard "${GUARD_BASE[@]}"
LAKE_LOG="$(mktemp)"
T0="$(date +%s)"
LAKE_RC=0
(cd "$CO" && /usr/bin/time -v lake build "${TIER_MODS[@]}") > "$LAKE_LOG" 2>&1 || LAKE_RC=$?
T1="$(date +%s)"
LAKE_ELAPSED=$((T1 - T0))
LAKE_RSS_KB="$(grep -m1 'Maximum resident set size' "$LAKE_LOG" | awk -F: '{gsub(/[^0-9]/,"",$2); print $2}' || true)"
if [ "$LAKE_RC" -ne 0 ]; then
  tail -n 50 "$LAKE_LOG" >&2
  rm -f "$LAKE_LOG"
  echo "ERROR: lake build of 7 tier modules failed (rc=$LAKE_RC)" >&2
  exit 1
fi
if [ -z "$LAKE_RSS_KB" ] || ! [[ "$LAKE_RSS_KB" =~ ^[0-9]+$ ]] || [ "$LAKE_RSS_KB" -le 0 ]; then
  rm -f "$LAKE_LOG"
  echo "ERROR: could not parse peak RSS from lake build" >&2
  exit 1
fi
rm -f "$LAKE_LOG"
echo "METRIC[lake_build_7_tiers]: elapsed=${LAKE_ELAPSED}s peak_rss_kb=${LAKE_RSS_KB} rc=0"

# 3. Progressive 7-tier selective translation & dual-kernel check
RESULTS_JSON="$(mktemp)"
ML_BAK=""
BR_BAK=""
ML_SRC="$GEN_DIR/ml/src/CFDBridge.antt"
BR_SRC="$GEN_DIR/bridge/src/Bridge.antt"
restore_gen() {
  if [ -n "${ML_BAK:-}" ] && [ -f "$ML_BAK" ]; then
    cp "$ML_BAK" "$ML_SRC" 2>/dev/null || true
    rm -f "$ML_BAK"
    ML_BAK=""
  fi
  if [ -n "${BR_BAK:-}" ] && [ -f "$BR_BAK" ]; then
    cp "$BR_BAK" "$BR_SRC" 2>/dev/null || true
    rm -f "$BR_BAK"
    BR_BAK=""
  fi
}
cleanup_tmp() {
  restore_gen
  rm -f "$RESULTS_JSON"
  rm -rf "$INC_DIR"
}
trap cleanup_tmp EXIT
printf '[]\n' > "$RESULTS_JSON"

run_tier() {
  local tier="$1"
  local kind="$2"   # core | extended | float_probe
  local mod="$3"
  local root="$4"
  local work="$TOOLCHAIN_DIR/work_0a5_${tier}"

  rm -rf "$work"
  phase0a_guard "${GUARD_BASE[@]}"

  local tlog t0 t1 wall_s rc work_bytes
  tlog="$(mktemp)"
  t0="$(date +%s)"
  rc=0
  bash "$SCRIPT_DIR/phase0a_translate.sh" "$CO" "$work" \
    --imports "$mod" --roots "$root" > "$tlog" 2>&1 || rc=$?
  t1="$(date +%s)"
  wall_s=$((t1 - t0))

  if [ -d "$work" ]; then
    work_bytes="$(du -sb "$work" | awk '{print $1}')"
  else
    work_bytes=0
  fi

  python3 - "$tier" "$kind" "$mod" "$root" "$rc" "$wall_s" "$work_bytes" "$tlog" "$work" "$RESULTS_JSON" <<'PY'
import json, re, sys
from pathlib import Path

tier, kind, mod, root, rc_s, wall_s, work_bytes_s, tlog_p, work_p, res_p = sys.argv[1:]
rc = int(rc_s)
wall = int(wall_s)
work_bytes = int(work_bytes_s)
log = Path(tlog_p).read_text("utf-8", errors="replace")
work = Path(work_p)
policy = {"Prim.Axiom.ac", "Prim.Axiom.lem", "coded.Choice.eps"}

# Fatal checks: guard failures and disallowed/refused axioms
if re.search(r'GUARD FAIL:|resolves outside', log):
    sys.stderr.write(f"FATAL[{tier}]: host guard failure detected in log\n")
    sys.stderr.write("\n".join(log.splitlines()[-30:]) + "\n")
    sys.exit(1)

if re.search(r'ERROR:\s*disallowed axiom|does not accept the axiom|these have no proof, and --allow-axioms', log):
    sys.stderr.write(f"FATAL[{tier}]: disallowed or refused axiom detected in log\n")
    sys.stderr.write("\n".join(log.splitlines()[-30:]) + "\n")
    sys.exit(1)

ax_file = work / "statements" / "axioms.txt"
axioms = None
if ax_file.is_file() and ax_file.stat().st_size > 0:
    found_ax = []
    for raw in ax_file.read_text("utf-8", errors="replace").splitlines():
        ln = raw.strip()
        if not ln or ln.startswith("--"):
            continue
        m = re.match(r'^axiom\s+"([^"]+)"', ln)
        if m:
            ax = m.group(1)
            if ax not in policy:
                sys.stderr.write(f"FATAL[{tier}]: disallowed axiom {ax!r} in {ax_file}\n")
                sys.exit(1)
            if ax not in found_ax:
                found_ax.append(ax)
    axioms = sorted(found_ax)

def parse_metric(name):
    m = re.search(rf'METRIC\[{re.escape(name)}\]:\s*elapsed=(\d+)s\s+peak_rss_kb=(\d+)\s+rc=(\d+)', log)
    if not m:
        return None
    return {"elapsed": int(m.group(1)), "rss_kb": int(m.group(2)), "rc": int(m.group(3))}

m_dump = parse_metric("dump")
m_tr = parse_metric("translate")
m_chk = parse_metric("check")

def count_tsv(path):
    if not path.is_file():
        return None
    lines = [l for l in path.read_text("utf-8", errors="replace").splitlines() if l.strip()]
    return len(lines)

fail_tsv_n = count_tsv(work / "out" / "fail.tsv")
left_out_n = count_tsv(work / "left-out.tsv")
# Also parse "X of Y declarations are kept; Z weren't translated or were refused"
m_kept = re.search(r'(\d+)\s+of\s+(\d+)\s+declarations are kept;\s+(\d+)\s+weren\'t translated or were refused,\s+and\s+(\d+)\s+more use those', log)
kept = int(m_kept.group(1)) if m_kept else None
total = int(m_kept.group(2)) if m_kept else None
refused = int(m_kept.group(3)) if m_kept else None
cascade = int(m_kept.group(4)) if m_kept else None

m_attr = re.search(rf'ATTRIBUTION\[{re.escape(root)}\]\s*->\s*(.+)', log)
attr_line = m_attr.group(1).strip() if m_attr else "N/A"

if rc == 0:
    if "TRANSLATE_STATUS=PASS" not in log:
        sys.stderr.write(f"FATAL[{tier}]: rc=0 but TRANSLATE_STATUS=PASS missing\n")
        sys.exit(1)
    if not (m_dump and m_tr and m_chk and kept is not None and total is not None and axioms is not None):
        sys.stderr.write(f"FATAL[{tier}]: rc=0 but required metrics missing\n")
        sys.exit(1)
    status = "PASS"
    unsupported = (refused or 0) + (cascade or 0) + (fail_tsv_n or 0)
    if kept != total or unsupported != 0:
        sys.stderr.write(f"FATAL[{tier}]: PASS reported but kept={kept}/{total}, unsupported={unsupported}\n")
        sys.exit(1)
else:
    if kind == "core":
        sys.stderr.write(f"FATAL[{tier}]: required core tier failed (rc={rc})\n")
        sys.stderr.write("\n".join(log.splitlines()[-40:]) + "\n")
        sys.exit(1)
    if m_dump and m_dump["rc"] != 0:
        status = "FAIL:dump"
        unsupported = "N/A"
    elif m_tr and m_tr["rc"] != 0:
        status = "FAIL:translate"
        if fail_tsv_n is None:
            sys.stderr.write(f"FATAL[{tier}]: FAIL:translate but out/fail.tsv missing\n")
            sys.exit(1)
        unsupported = fail_tsv_n
    elif m_chk and m_chk["rc"] == 3:
        status = "FAIL:check_no_verdict"
        unsupported = left_out_n if left_out_n is not None else (fail_tsv_n if fail_tsv_n is not None else "N/A")
    elif m_chk and m_chk["rc"] != 0:
        status = "FAIL:check"
        unsupported = left_out_n if left_out_n is not None else (fail_tsv_n if fail_tsv_n is not None else "N/A")
    elif m_chk and m_chk["rc"] == 0 and (refused or 0) > 0:
        status = "FAIL:check"
        unsupported = (refused or 0) + (cascade or 0)
    else:
        sys.stderr.write(f"FATAL[{tier}]: unrecognized failure stage (rc={rc})\n")
        sys.stderr.write("\n".join(log.splitlines()[-40:]) + "\n")
        sys.exit(1)

rss_vals = [m["rss_kb"] for m in (m_dump, m_tr, m_chk) if m is not None]
peak_rss_kb = max(rss_vals) if rss_vals else 0
dtc_s = sum(m["elapsed"] for m in (m_dump, m_tr, m_chk) if m is not None) if (m_dump and m_tr and m_chk) else None

# Capture first 3 diagnostic lines from fail.tsv or left-out.tsv if any
diag_sample = []
for p in (work / "out" / "fail.tsv", work / "left-out.tsv"):
    if p.is_file():
        ls = [l.strip() for l in p.read_text("utf-8", errors="replace").splitlines() if l.strip()]
        if ls:
            diag_sample.append(f"{p.name}({len(ls)}): " + " | ".join(ls[:3]))

rec = {
    "tier": tier,
    "kind": kind,
    "module": mod,
    "root": root,
    "status": status,
    "kept": kept if kept is not None else "N/A",
    "total": total if total is not None else "N/A",
    "unsupported": unsupported,
    "fail_tsv": fail_tsv_n if fail_tsv_n is not None else "N/A",
    "left_out": left_out_n if left_out_n is not None else "N/A",
    "wall_s": wall,
    "dtc_s": dtc_s if dtc_s is not None else "N/A",
    "dump_s": m_dump["elapsed"] if m_dump else "N/A",
    "tr_s": m_tr["elapsed"] if m_tr else "N/A",
    "chk_s": m_chk["elapsed"] if m_chk else "N/A",
    "peak_rss_kb": peak_rss_kb,
    "work_bytes": work_bytes,
    "axioms": axioms if axioms is not None else "N/A",
    "attribution": attr_line,
    "diag_sample": diag_sample,
}

arr = json.loads(Path(res_p).read_text("utf-8"))
arr.append(rec)
Path(res_p).write_text(json.dumps(arr, indent=2) + "\n", encoding="utf-8")

print(
    f"TIER_SUMMARY[{tier}]: kind={kind} status={status} kept={rec['kept']}/{rec['total']} "
    f"unsupported={rec['unsupported']} wall={wall}s dtc={rec['dtc_s']}s "
    f"peak_rss_kb={peak_rss_kb} work_bytes={work_bytes} axioms={rec['axioms']}"
)
if attr_line != "N/A":
    print(f"TIER_ATTRIBUTION[{tier}]: {attr_line}")
for ds in diag_sample:
    print(f"TIER_DIAG[{tier}]: {ds}")
PY

  rm -f "$tlog"
  rm -rf "$work"
}

run_tier "burgers_1d"          "core"        "CFDLean.Schemes.Burgers.RusanovStability"              "CFDLean.Burgers.Rusanov.step_bounds"
run_tier "euler_1d_positivity" "core"        "CFDLean.Schemes.Euler.FV1DPositivity"                  "CFDLean.Euler1D.step_admissible"
run_tier "ssp_rk3"             "extended"    "CFDLean.Schemes.Burgers.RusanovSSP"                    "CFDLean.Burgers.Rusanov.ssprk3Step_iterate_stable"
run_tier "hll_flux"            "extended"    "CFDLean.Exec.FV.Contracts.Blocks.Extension.HLL"        "CFDLean.Exec.FV.Contracts.Blocks.burgersHLL_fluxContract"
run_tier "higher_order_muscl"  "extended"    "CFDLean.Schemes.Burgers.RusanovLimiters"               "CFDLean.Burgers.Rusanov.musclSsprk3Step_minmodFactor_iterate_stable"
run_tier "euler_2d"            "extended"    "CFDLean.Schemes.FixedMeshEuler"                        "CFDLean.FixedEuler.component_balance"
run_tier "binary64"            "float_probe" "CFDLean.Exec.E1.Binary64"                              "CFDLean.Exec.E1.value_isSome"

# 4. Timed incremental edit-and-re-run measurement
phase0a_guard "${GUARD_BASE[@]}"
rm -rf "$INC_DIR"
mkdir -p "$INC_DIR"
EPOCH_TAG="$(date +%s)"

cp "$CO/CFDLean/Schemes/Burgers/RusanovStability.lean" "$INC_DIR/RusanovStability.lean"
printf '\n-- inc-edit-%s\n' "$EPOCH_TAG" >> "$INC_DIR/RusanovStability.lean"
INC_B_LOG="$(mktemp)"
T0="$(date +%s)"
(cd "$CO" && /usr/bin/time -v lake env lean -R "$INC_DIR" -o "$INC_DIR/RusanovStability.olean" "$INC_DIR/RusanovStability.lean") > "$INC_B_LOG" 2>&1
T1="$(date +%s)"
INC_B_LEAN_S=$((T1 - T0))
INC_B_LEAN_RSS="$(grep -m1 'Maximum resident set size' "$INC_B_LOG" | awk -F: '{gsub(/[^0-9]/,"",$2); print $2}')"
rm -f "$INC_B_LOG"
echo "METRIC[inc_lean_burgers_1d]: elapsed=${INC_B_LEAN_S}s peak_rss_kb=${INC_B_LEAN_RSS}"

cp "$CO/CFDLean/Schemes/Euler/FV1DPositivity.lean" "$INC_DIR/FV1DPositivity.lean"
printf '\n-- inc-edit-%s\n' "$EPOCH_TAG" >> "$INC_DIR/FV1DPositivity.lean"
INC_E_LOG="$(mktemp)"
T0="$(date +%s)"
(cd "$CO" && /usr/bin/time -v lake env lean -R "$INC_DIR" -o "$INC_DIR/FV1DPositivity.olean" "$INC_DIR/FV1DPositivity.lean") > "$INC_E_LOG" 2>&1
T1="$(date +%s)"
INC_E_LEAN_S=$((T1 - T0))
INC_E_LEAN_RSS="$(grep -m1 'Maximum resident set size' "$INC_E_LOG" | awk -F: '{gsub(/[^0-9]/,"",$2); print $2}')"
rm -f "$INC_E_LOG"
echo "METRIC[inc_lean_euler_1d]: elapsed=${INC_E_LEAN_S}s peak_rss_kb=${INC_E_LEAN_RSS}"

# Untimed warm-up build of rattle_bridge_smoke (stages generated/ and warms Bazel cache)
phase0a_guard "${GUARD_BASE[@]}"
WARMUP_LOG="$(mktemp)"
bash "$SCRIPT_DIR/phase0a_rattle_integration.sh" --warm > "$WARMUP_LOG" 2>&1 || {
  tail -n 40 "$WARMUP_LOG" >&2
  rm -f "$WARMUP_LOG"
  echo "ERROR: untimed warm-up rattle_bridge_smoke build failed" >&2
  exit 1
}
rm -f "$WARMUP_LOG"

if [ ! -f "$ML_SRC" ] || [ ! -f "$BR_SRC" ]; then
  echo "ERROR: expected staged files $ML_SRC and $BR_SRC missing after warm-up" >&2
  exit 1
fi
ML_BAK="$(mktemp)"
BR_BAK="$(mktemp)"
cp "$ML_SRC" "$ML_BAK"
cp "$BR_SRC" "$BR_BAK"

printf '\n-- inc-edit-%s\n' "$EPOCH_TAG" >> "$ML_SRC"
printf '\n-- inc-edit-%s\n' "$EPOCH_TAG" >> "$BR_SRC"

BAZEL_INC_LOG="$(mktemp)"
T0="$(date +%s)"
BAZEL_INC_RC=0
taskset -c 0,1 bazel --nohome_rc --nosystem_rc build \
  --disk_cache= --remote_cache= --define checked=off --lockfile_mode=off \
  //phase0a/rattle_bridge_smoke:rattle_bridge_smoke > "$BAZEL_INC_LOG" 2>&1 || BAZEL_INC_RC=$?
T1="$(date +%s)"
INC_RATTLE_S=$((T1 - T0))
restore_gen

if [ "$BAZEL_INC_RC" -ne 0 ]; then
  tail -n 40 "$BAZEL_INC_LOG" >&2
  rm -f "$BAZEL_INC_LOG"
  echo "ERROR: incremental warm rattle_bridge_smoke rebuild failed (rc=$BAZEL_INC_RC)" >&2
  exit 1
fi
if ! grep -Eq '[1-9][0-9]* processwrapper-sandbox' "$BAZEL_INC_LOG"; then
  tail -n 30 "$BAZEL_INC_LOG" >&2
  rm -f "$BAZEL_INC_LOG"
  echo "ERROR: incremental warm rattle_bridge_smoke rebuild executed 0 sandbox actions" >&2
  exit 1
fi
SANDBOX_ACTIONS="$(grep -Eo '[0-9]+ processwrapper-sandbox' "$BAZEL_INC_LOG" | tail -n 1)"
rm -f "$BAZEL_INC_LOG"
rm -rf "$INC_DIR"
echo "METRIC[inc_rattle_warm_rebuild]: elapsed=${INC_RATTLE_S}s actions='${SANDBOX_ACTIONS}'"

# 5. Total disk breakdown (1 GB = 10^9 bytes) & bridge effort line counts
du_req() {
  local p="$1"
  if [ ! -e "$p" ]; then
    echo "ERROR: required disk path missing: $p" >&2
    exit 1
  fi
  local b
  b="$(du -sb "$p" | awk '{print $1}')"
  if [ -z "$b" ] || [ "$b" -le 0 ]; then
    echo "ERROR: non-positive disk size for $p" >&2
    exit 1
  fi
  echo "$b"
}

du_opt() {
  local p="$1"
  if [ -e "$p" ]; then
    du -sb "$p" | awk '{print $1}'
  else
    echo 0
  fi
}

du_dir_nonneg() {
  local p="$1"
  if [ ! -d "$p" ]; then
    echo "ERROR: required disk directory missing: $p" >&2
    exit 1
  fi
  local b
  b="$(du -sb "$p" | awk '{print $1}')"
  if [ -z "$b" ] || ! [[ "$b" =~ ^[0-9]+$ ]]; then
    echo "ERROR: unparseable disk size for $p" >&2
    exit 1
  fi
  echo "$b"
}

D_CO="$(du_req "$CO")"
D_ELAN="$(du_req "$TOOLCHAIN_DIR/elan")"
D_CACHE="$(du_req "$TOOLCHAIN_DIR/cache")"
D_LAKE_CACHE="$(du_dir_nonneg "$TOOLCHAIN_DIR/lake-cache")"
D_TR_COPY="$(du_req "$TOOLCHAIN_DIR/translator_copy")"
D_TR_TARGET="$(du_req "$TOOLCHAIN_DIR/tr-target")"
D_GEN="$(du_req "$GEN_DIR")"
D_BAZEL="$(du_req "$TOOLCHAIN_DIR/bazel-cache")"

# Excluded host / Phase 0 / prior-experiment items (measured completely via whole .toolchain/ + rattle/rattle/build)
D_TOOLCHAIN_ALL="$(du_req "$TOOLCHAIN_DIR/")"
D_RATTLE_BUILD="$(du_opt "$REPO_ROOT/rattle/rattle/build")"
D_LEAN435_SMALL="$(du_opt "$TOOLCHAIN_DIR/lean435_small")"
D_ROUTE_A="$(du_opt "$TOOLCHAIN_DIR/cfd_lean_route_a")"
D_RUSTUP="$(du_opt "$TOOLCHAIN_DIR/rustup")"
D_CARGO="$(du_opt "$TOOLCHAIN_DIR/cargo")"
D_ANTT_TARGET="$(du_opt "$TOOLCHAIN_DIR/antt-target")"
D_BAZELISK="$(du_opt "$TOOLCHAIN_DIR/bazelisk")"
D_BIN="$(du_opt "$TOOLCHAIN_DIR/bin")"
D_TMP="$(du_opt "$TOOLCHAIN_DIR/tmp")"
D_OLD_WORK=0
for oldw in "$TOOLCHAIN_DIR"/work_0a1 "$TOOLCHAIN_DIR"/work_0a2_* "$TOOLCHAIN_DIR"/work_0a3 "$TOOLCHAIN_DIR"/work_0a3_ml; do
  if [ -e "$oldw" ]; then
    w_b="$(du -sb "$oldw" | awk '{print $1}')"
    D_OLD_WORK=$((D_OLD_WORK + w_b))
  fi
done

echo "=== BRIDGE EFFORT (wc -l) ==="
wc -l \
  "$REPO_ROOT/phase0a/bridge/CFDBridge.lean" \
  "$REPO_ROOT/phase0a/bridge/src/Lib.antt" \
  "$REPO_ROOT/phase0a/bridge/src/Statement.antt" \
  "$REPO_ROOT/phase0a/bridge/src/Facts.antt" \
  "$REPO_ROOT/phase0a/bridge/src/Bridge.antt" \
  "$REPO_ROOT/phase0a/rattle_bridge_smoke/src/main.rt" \
  "$REPO_ROOT/phase0a/rattle_bridge_smoke/specs/Lib.antt" \
  "$REPO_ROOT/phase0a/rattle_bridge_smoke/proofs/Lib.antt"

phase0a_guard "${GUARD_BASE[@]}"
FREE_4TB_END="$(free_bytes /media/rausa/4TB)"
FREE_SSD_END="$(free_bytes /media/rausa/cfdrattle_tc)"

# 6. Evaluate fixed PROPOSAL.md §5 pre-measurement threshold table & architecture
RATTLE_AX_FILE="$REPO_ROOT/bazel-bin/phase0a/rattle_bridge_smoke/rattle_bridge_smoke.verdict.axioms"
if [ ! -f "$RATTLE_AX_FILE" ]; then
  echo "ERROR: missing Rattle executable axiom file $RATTLE_AX_FILE" >&2
  exit 1
fi
python3 - "$RESULTS_JSON" \
  "$LAKE_RSS_KB" "$INC_B_LEAN_S" "$INC_E_LEAN_S" "$INC_RATTLE_S" \
  "$D_CO" "$D_ELAN" "$D_CACHE" "$D_LAKE_CACHE" "$D_TR_COPY" "$D_TR_TARGET" "$D_GEN" "$D_BAZEL" \
  "$D_TOOLCHAIN_ALL" "$D_RATTLE_BUILD" "$D_LEAN435_SMALL" "$D_ROUTE_A" "$D_OLD_WORK" \
  "$D_RUSTUP" "$D_CARGO" "$D_ANTT_TARGET" "$D_BAZELISK" "$D_BIN" "$D_TMP" \
  "$FREE_4TB_START" "$FREE_4TB_END" "$FREE_SSD_START" "$FREE_SSD_END" "$RATTLE_AX_FILE" <<'PY'
import json, re, sys
from pathlib import Path

args = sys.argv[1:]
results = json.loads(Path(args[0]).read_text("utf-8"))
lake_rss_kb = int(args[1])
inc_b_lean_s = int(args[2])
inc_e_lean_s = int(args[3])
inc_rattle_s = int(args[4])
d_co, d_elan, d_cache, d_lake_cache, d_tr_copy, d_tr_target, d_gen, d_bazel = [int(x) for x in args[5:13]]
d_tc_all, d_rattle_build, d_lean435_small, d_route_a, d_old_work = [int(x) for x in args[13:18]]
d_rustup, d_cargo, d_antt_target, d_bazelisk, d_bin, d_tmp = [int(x) for x in args[18:24]]
f4_s, f4_e, fs_s, fs_e = [int(x) for x in args[24:28]]
rattle_ax_path = Path(args[28])

by_tier = {r["tier"]: r for r in results}
b1 = by_tier["burgers_1d"]
e1 = by_tier["euler_1d_positivity"]

# Row 1: Closure size (max across core tiers)
row1_decls = max(b1["total"], e1["total"])
row1_col = "Pass" if row1_decls <= 25000 else ("Arch C" if row1_decls <= 80000 else "Arch D")

# Row 2a: Cold translate + check time (max total_tier_wall_s across core tiers)
row2a_cold_s = max(b1["wall_s"], e1["wall_s"])
row2a_col = "Pass" if row2a_cold_s <= 1800 else ("Arch C" if row2a_cold_s <= 5400 else "Arch D")

# Row 2b: Incremental edit time (max across core tiers)
inc_b_total_s = inc_b_lean_s + b1["wall_s"] + inc_rattle_s
inc_e_total_s = inc_e_lean_s + e1["wall_s"]
row2b_inc_s = max(inc_b_total_s, inc_e_total_s)
row2b_col = "Pass" if row2b_inc_s <= 120 else ("Arch C" if row2b_inc_s <= 300 else "Arch D")

# Row 3: Peak RAM (max single-process RSS across lake_build and core tiers)
row3_rss_kb = max(lake_rss_kb, b1["peak_rss_kb"], e1["peak_rss_kb"])
row3_gib = row3_rss_kb / (1024 * 1024)
row3_col = "Pass" if row3_gib <= 32.0 else ("Arch C" if row3_gib <= 48.0 else "Arch D")

# Row 4: Total disk (1 GB = 10^9 bytes)
max_tier_work = max(r["work_bytes"] for r in results)
disk_phase0a_bytes = max_tier_work + d_co + d_elan + d_cache + d_lake_cache + d_tr_copy + d_tr_target + d_gen + d_bazel
disk_phase0a_gb = disk_phase0a_bytes / 1e9
row4_col = "Pass" if disk_phase0a_gb <= 25.0 else ("Arch C" if disk_phase0a_gb <= 45.0 else "Arch D")

# Full host total: entire .toolchain/ + rattle/rattle/build + generated + max_tier_work (zero omitted folders)
disk_with_excl_bytes = d_tc_all + d_rattle_build + d_gen + max_tier_work
disk_with_excl_gb = disk_with_excl_bytes / 1e9
row4_with_excl_col = "Pass" if disk_with_excl_gb <= 25.0 else ("Arch C" if disk_with_excl_gb <= 45.0 else "Arch D")
d_other_tc = d_rustup + d_cargo + d_antt_target + d_bazelisk + d_bin + d_tmp

# Row 5: Unsupported declarations in core tiers
row5_unsup = max(b1["unsupported"], e1["unsupported"])
row5_col = "Pass" if row5_unsup == 0 else ("Arch C" if row5_unsup <= 10 else "Arch D")

# Row 6: Axioms union (core tiers + parsed 0A-4 Rattle executable verdict.axioms)
policy = {"Prim.Axiom.ac", "Prim.Axiom.lem", "coded.Choice.eps"}
rattle_exec_axioms = set()
for raw in rattle_ax_path.read_text("utf-8").splitlines():
    ln = raw.strip()
    m = re.match(r'^axiom\s+([A-Za-z0-9_.-]+),\s+in\s+', ln) or re.match(r'^axiom\s+"([^"]+)"\s+', ln)
    if m:
        rattle_exec_axioms.add(m.group(1))
if not rattle_exec_axioms:
    raise SystemExit(f"ERROR: no axioms parsed from {rattle_ax_path}")
row6_axioms = sorted(set(b1["axioms"]) | set(e1["axioms"]) | rattle_exec_axioms)
row6_col = "Pass" if set(row6_axioms).issubset(policy) else "Arch D"

cols = [row1_col, row2a_col, row2b_col, row3_col, row4_col, row5_col, row6_col]
if "Arch D" in cols:
    arch = "D"
elif "Arch C" in cols:
    arch = "C"
else:
    arch = "B"  # Selection rule: native reals.Dedekind.ℝ interoperability needed for Rattle f64 Near refinement

print("\n=== INCREMENTAL EDIT SUMMARY ===")
print(f"INC_EDIT[burgers_1d]: lean={inc_b_lean_s}s + translate_check={b1['wall_s']}s + rattle_warm={inc_rattle_s}s = {inc_b_total_s}s")
print(f"INC_EDIT[euler_1d_positivity]: lean={inc_e_lean_s}s + translate_check={e1['wall_s']}s = {inc_e_total_s}s (no Rattle executable until Phase 1A)")

print("\n=== DISK BREAKDOWN (1 GB = 10^9 bytes) ===")
print(f"DISK_COMPONENT[max_tier_work]={max_tier_work} ({max_tier_work/1e9:.3f} GB)")
print(f"DISK_COMPONENT[cfd_lean_route_b]={d_co} ({d_co/1e9:.3f} GB)")
print(f"DISK_COMPONENT[elan]={d_elan} ({d_elan/1e9:.3f} GB)")
print(f"DISK_COMPONENT[cache]={d_cache} ({d_cache/1e9:.3f} GB)")
print(f"DISK_COMPONENT[lake_cache]={d_lake_cache} ({d_lake_cache/1e9:.3f} GB)")
print(f"DISK_COMPONENT[translator_copy]={d_tr_copy} ({d_tr_copy/1e9:.3f} GB)")
print(f"DISK_COMPONENT[tr_target]={d_tr_target} ({d_tr_target/1e9:.3f} GB)")
print(f"DISK_COMPONENT[rattle_bridge_generated]={d_gen} ({d_gen/1e9:.3f} GB)")
print(f"DISK_COMPONENT[bazel_cache]={d_bazel} ({d_bazel/1e9:.3f} GB)")
print(f"DISK_TOTAL_PHASE0A={disk_phase0a_bytes} ({disk_phase0a_gb:.2f} GB) -> {row4_col}")
print(f"DISK_EXCLUDED[rattle_build={d_rattle_build/1e9:.2f}GB lean435_small={d_lean435_small/1e9:.2f}GB cfd_lean_route_a={d_route_a/1e9:.2f}GB old_work={d_old_work/1e9:.2f}GB host_tc_misc={d_other_tc/1e9:.2f}GB (rustup={d_rustup/1e9:.2f},cargo={d_cargo/1e9:.2f},antt_target={d_antt_target/1e9:.2f},bazelisk={d_bazelisk/1e9:.2f},bin={d_bin/1e9:.2f},tmp={d_tmp/1e9:.2f})]")
print(f"DISK_TOTAL_WITH_EXCLUDED={disk_with_excl_bytes} ({disk_with_excl_gb:.2f} GB) -> {row4_with_excl_col}")

print("\n=== FILLED PROPOSAL.md §5 PHASE 0A.5 THRESHOLD TABLE ===")
print("| Criterion | Measured (Core 1D Worst) | Pass (A/B) | Fallback (C) | Required D | Result |")
print("|---|---|---|---|---|---|")
print(f"| Closure size | {row1_decls} decls (burgers={b1['total']}, euler={e1['total']}) | <= 25,000 | 25,001-80,000 | > 80,000 | {row1_col} |")
print(f"| Cold translate + check (2 threads) | {row2a_cold_s}s ({row2a_cold_s/60:.2f} min) | <= 30 min | 30-90 min | > 90 min | {row2a_col} |")
print(f"| Incremental edit (2 threads) | {row2b_inc_s}s ({row2b_inc_s/60:.2f} min) | <= 2 min | <= 5 min | > 5 min | {row2b_col} |")
print(f"| Peak RAM (host: 62 GiB) | {row3_gib:.2f} GiB (0A-4 cold Bazel+Rattle: 13.74 GiB) | <= 32 GiB | 32-48 GiB | > 48 GiB | {row3_col} |")
print(f"| Disk footprint (Phase 0A total) | {disk_phase0a_gb:.2f} GB (with excluded: {disk_with_excl_gb:.2f} GB) | <= 25 GB | 25-45 GB | > 45 GB | {row4_col} |")
print(f"| Unsupported decls (core closure) | {row5_unsup} | 0 | 1-10 | > 10 or core | {row5_col} |")
print(f"| Axioms in verdict | {row6_axioms} | subset of {{lem,ac,eps}} | same | any disallowed | {row6_col} |")
print(f"\nIMPLIED_ARCHITECTURE={arch}")
print(f"SCALABILITY_DISK_FREE: free_4tb_start={f4_s} free_4tb_end={f4_e} free_ssd_start={fs_s} free_ssd_end={fs_e}")
print("SCALABILITY_STATUS=PASS")
PY
