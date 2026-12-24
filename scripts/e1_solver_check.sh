#!/usr/bin/env bash
# Phase 1A: checks one milestone of euler1d/solver.
#   e1_solver_check.sh ID [--warm]
# euler1d/solver/checks/ID.txt holds the exact texts (contracts, definitions, theorem statements)
# that must be in the sources, and the negative tests. See the parser below for the format.
set -euo pipefail

ID="${1:-}"; shift || true
WARM=0
while [ $# -gt 0 ]; do
  case "$1" in
    --warm) WARM=1; shift ;;
    *) echo "Usage: $0 ID [--warm]" >&2; exit 2 ;;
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

PKG="euler1d/solver"
SPEC="$PKG/checks/$ID.txt"
[ -f "$SPEC" ] || { echo "ERROR: no $SPEC" >&2; exit 2; }
GUARD_DIRS=("$TOOLCHAIN_DIR/bazel-cache")
NEG_LOG="$(mktemp)"; RSS_FILE="$(mktemp)"; NEG_LIST="$(mktemp)"; SAMPLER_PID=""
stop_sampler() {
  if [ -n "$SAMPLER_PID" ]; then
    kill "$SAMPLER_PID" 2>/dev/null || true
    wait "$SAMPLER_PID" 2>/dev/null || true
    SAMPLER_PID=""
  fi
}
trap 'stop_sampler; rm -f "$NEG_LOG" "$RSS_FILE" "$NEG_LIST"' EXIT

FREE_4TB_START="$(free_bytes /media/rausa/4TB)"
FREE_SSD_START="$(free_bytes /media/rausa/cfdrattle_tc)"

# 1. Every rattle_binary has o3 = True and fallback = False; nothing switches proofs or axioms on.
# 2. Every text block of checks/ID.txt is in its file exactly once (comment lines dropped, white space
#    normalized). Block format:  @@ FILE | LABEL  then the text, up to the next line that starts with @@.
# 3. Negative tests:  @@neg TARGET | SOURCE | OLD | NEW | PROOF
#    SOURCE differs from src/main.rt only by OLD -> NEW on one line, and TARGET must fail in proof
#    checking with exactly one error, inside the proof PROOF of proofs/Lib.antt.
python3 - "$PKG" "$SPEC" "$NEG_LIST" <<'PY'
import re, sys
from pathlib import Path

root, spec, neg_out = map(Path, sys.argv[1:])
build = (root / "BUILD.bazel").read_text("utf-8")
rules = re.findall(r"^rattle_binary\($(.*?)^\)$", build, re.M | re.S)
if not rules or len(rules) != len(re.findall(r"^\w+\(", build, re.M)) - 1:
    raise SystemExit("ERROR: BUILD.bazel must hold only load(...) and rattle_binary(...)")
for rule in rules:
    attrs = re.findall(r"(\w+)\s*=", re.sub(r'"[^"]*"', "", rule))
    if not set(attrs) <= {"name", "fallback", "o3", "deps", "proofs", "root", "specs", "srcs"}:
        raise SystemExit(f"ERROR: attribute not allowed in BUILD.bazel (such as proved, axioms): {attrs}")
    if "    fallback = False,\n" not in rule or "    o3 = True,\n" not in rule:
        raise SystemExit("ERROR: a rattle_binary lacks fallback = False or o3 = True")
print("BUILD_BAZEL_OK=PASS")

def text(path):
    comment = "//" if path.suffix == ".rt" else "--"
    lines = path.read_text("utf-8").splitlines()
    return " ".join(" ".join(l for l in lines if not l.lstrip().startswith(comment)).split())

blocks, negs, cur = [], [], None
for line in spec.read_text("utf-8").splitlines():
    if line.startswith("@@neg "):
        negs.append([p.strip() for p in line[6:].split(" | ")]); cur = None
    elif line.startswith("@@ "):
        name, label = [p.strip() for p in line[3:].split("|")]
        cur = [name, label, []]; blocks.append(cur)
    elif cur is not None:
        cur[2].append(line)
    elif line.strip() and not line.startswith("#"):
        raise SystemExit(f"ERROR: stray line in {spec}: {line!r}")
if not blocks or not negs:
    raise SystemExit("ERROR: no text blocks or no negative test")
for name, label, lines in blocks:
    want = " ".join(" ".join(lines).split())
    if not want or text(root / name).count(want) != 1:
        raise SystemExit(f"ERROR: {root / name}: expected exactly one: {label}")
print(f"CONTRACTS_AND_SPECS_OK=PASS ({len(blocks)} blocks)")

main = (root / "src/main.rt").read_text("utf-8")
with neg_out.open("w") as out:
    for target, source, old, new, proof in negs:
        if main.count(old) != 1 or (root / source).read_text("utf-8") != main.replace(old, new):
            raise SystemExit(f"ERROR: {source} is not src/main.rt with {old!r} -> {new!r}")
        lines = (root / "proofs/Lib.antt").read_text("utf-8").splitlines()
        starts = [i for i, l in enumerate(lines, 1) if l.startswith(f"pub {proof} : ")]
        if len(starts) != 1:
            raise SystemExit(f"ERROR: cannot find the proof {proof}")
        ends = [i for i, l in enumerate(lines, 1) if i > starts[0] and re.match(r"(pub |--|[\w-]+ :)", l)]
        print(target, starts[0], (ends or [len(lines) + 1])[0] - 1, proof, file=out)
print(f"NEGATIVE_DIFF_OK=PASS ({len(negs)} sources)")
PY

# 4. Verified build of the program, with an RSS sample every 10 s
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
bash "$SCRIPT_DIR/verified_build.sh" "${VB_ARGS[@]}" "//$PKG:euler1d_solver" "$PKG/euler1d_solver"
T1="$(date +%s)"
stop_sampler
echo "VERDICT_AND_ZERO_AXIOMS_OK=PASS"
echo "METRIC[euler1d_solver_build]: elapsed=$((T1 - T0))s peak_combined_rss_kb=$(cat "$RSS_FILE")"

# 5. Each negative source must fail in proof checking, inside the named proof and nowhere else
while read -r target first last proof; do
  phase0a_guard "${GUARD_DIRS[@]}"
  rc=0
  taskset -c 0,1 bazel --nohome_rc --nosystem_rc build \
    --disk_cache= --remote_cache= --define checked=off --lockfile_mode=off \
    "//$PKG:$target" > "$NEG_LOG" 2>&1 < /dev/null || rc=$?
  if [ "$rc" -eq 0 ]; then
    echo "ERROR: negative test $target unexpectedly passed" >&2
    exit 1
  fi
  if ! grep -Fq "Checking the theorem of //$PKG:$target failed" "$NEG_LOG" \
     || ! python3 - "$NEG_LOG" "$PKG/proofs/Lib.antt" "$first" "$last" <<'PY'
import re, sys
log, path, first, last = open(sys.argv[1]).read(), sys.argv[2], int(sys.argv[3]), int(sys.argv[4])
places = re.findall(r"^\s*--> (\S+?):(\d+):\d+", log, re.M)
sys.exit(0 if len(places) == 1 and "\nfound 1 error\n" in log and all(p == path and first <= int(n) <= last for p, n in places) else 1)
PY
  then
    tail -n 40 "$NEG_LOG" >&2
    echo "ERROR: negative test $target did not fail in the proof $proof only" >&2
    exit 1
  fi
  echo "NEGATIVE_TEST[$target]=PASS (rc=$rc, proof $proof, proofs/Lib.antt:$first-$last)"
  grep -E '^error|^\s*-->|^found' "$NEG_LOG" | cut -c1-300
done < "$NEG_LIST"

phase0a_guard "${GUARD_DIRS[@]}"
echo "E1_SOLVER_DISK: free_4tb_start=$FREE_4TB_START free_4tb_end=$(free_bytes /media/rausa/4TB) free_ssd_start=$FREE_SSD_START free_ssd_end=$(free_bytes /media/rausa/cfdrattle_tc)"
echo "E1_SOLVER_STATUS[$ID]=PASS"
