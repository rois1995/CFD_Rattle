#!/usr/bin/env bash
# Phase 1S: checks one milestone of blocks1d/ (or of blocks/, see scripts/blocks_check.sh).
#   s1_check.sh ID [--warm] [--contracts-and-negatives]
# blocks1d/checks/ID.txt holds the exact texts that must be in the sources, the programs to build, the
# negative tests, the machine-code checks and the time limits. See the parser below for the format.
set -euo pipefail

ID="${1:-}"; shift || true
WARM=0
PARTIAL=0
while [ $# -gt 0 ]; do
  case "$1" in
    --warm) WARM=1; shift ;;
    --contracts-and-negatives) PARTIAL=1; shift ;;
    *) echo "Usage: $0 ID [--warm] [--contracts-and-negatives]" >&2; exit 2 ;;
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

PKG="${S1_PKG:-blocks1d}"  # scripts/blocks_check.sh sets it to blocks
SPEC="$PKG/checks/$ID.txt"
[ -f "$SPEC" ] || { echo "ERROR: no $SPEC" >&2; exit 2; }
GUARD_DIRS=("$TOOLCHAIN_DIR/bazel-cache")
WORK="$(mktemp -d)"; SAMPLER_PID=""
stop_sampler() {
  if [ -n "$SAMPLER_PID" ]; then
    kill "$SAMPLER_PID" 2>/dev/null || true
    wait "$SAMPLER_PID" 2>/dev/null || true
    SAMPLER_PID=""
  fi
}
trap 'stop_sampler; rm -rf "$WORK"' EXIT

FREE_4TB_START="$(free_bytes /media/rausa/4TB)"
FREE_SSD_START="$(free_bytes /media/rausa/cfdrattle_tc)"

# Format of checks/ID.txt (paths from blocks1d/):
# @@ FILE | LABEL       then a text, up to the next line that starts with @@. It must be in FILE exactly once
#                       (comment lines dropped, white space normalized).
# @@same FILE | OTHER | NAMES
#                       each definition or function of NAMES (with ", ") has the same text in FILE and in OTHER (a path
#                       from the repository root): comment lines dropped, white space normalized. For a function, the
#                       contract is left out if NAMES starts with "code of ".
# @@bin DIR:TARGET      a program: verified build, zero axioms, exit code 0. //PKG:TARGET is a program outside blocks1d/.
# @@neg DIR:TARGET | SOURCE | ORIGINAL | OLD | NEW | PROOFS | PROOF
#                       SOURCE is ORIGINAL with OLD -> NEW on one line. TARGET must fail in the proving steps
#                       with exactly one error, inside the proof PROOF of the file PROOFS. If PROOF starts with
#                       "impl", it is the first line of an impl in SOURCE: Rattle reports a proof of a law that
#                       has the wrong type there.
# @@inline DIR:TARGET | FUNCTION | ALLOWED
#                       the machine code of FUNCTION holds a multiplication, and calls only ALLOWED (names with ", "). An indirect
#                       call, or a jump to another function, fails too.
# @@time DIR:TARGET | BASE | LIMIT | RUNS
#                       median user+system CPU time of TARGET <= LIMIT * that of BASE, RUNS runs of each in turn.
#                       Rows with the same RUNS are measured together.
python3 - "$PKG" "$SPEC" "$WORK" <<'PY'
import re, sys
from pathlib import Path

root, spec, work = map(Path, sys.argv[1:])
allowed = {"name", "fallback", "o3", "deps", "proofs", "root", "specs", "srcs"}
builds = sorted(root.rglob("BUILD.bazel"))
for path in builds:
    build = path.read_text("utf-8")
    rules = re.findall(r"^(rattle_binary|rattle_library)\($(.*?)^\)$", build, re.M | re.S)
    if not rules or len(rules) != len(re.findall(r"^\w+\(", build, re.M)) - 1:
        raise SystemExit(f"ERROR: {path} must hold only load(...), rattle_binary(...) and rattle_library(...)")
    for kind, rule in rules:
        attrs = re.findall(r"(\w+)\s*=", re.sub(r'"[^"]*"', "", rule))
        if not set(attrs) <= allowed:
            raise SystemExit(f"ERROR: attribute not allowed in {path} (such as proved, axioms): {attrs}")
        if kind == "rattle_binary" and ("    fallback = False,\n" not in rule or "    o3 = True,\n" not in rule):
            raise SystemExit(f"ERROR: a rattle_binary in {path} lacks fallback = False or o3 = True")
print(f"BUILD_BAZEL_OK=PASS ({len(builds)} files)")

def text(path):
    comment = "//" if path.suffix == ".rt" else "--"
    lines = path.read_text("utf-8").splitlines()
    return " ".join(" ".join(l for l in lines if not l.lstrip().startswith(comment)).split())

blocks, lists, cur = [], {"same": [], "bin": [], "neg": [], "inline": [], "time": []}, None
for line in spec.read_text("utf-8").splitlines():
    m = re.match(r"@@(same|bin|neg|inline|time) (.*)", line)
    if m:
        lists[m[1]].append([p.strip() for p in m[2].split(" | ")]); cur = None
    elif line.startswith("@@ "):
        name, label = [p.strip() for p in line[3:].split("|")]
        cur = [name, label, []]; blocks.append(cur)
    elif cur is not None:
        cur[2].append(line)
    elif line.strip() and not line.startswith("#"):
        raise SystemExit(f"ERROR: stray line in {spec}: {line!r}")
if not blocks or not lists["bin"] or not lists["neg"]:
    raise SystemExit("ERROR: no text blocks, no program or no negative test")
for name, label, lines in blocks:
    want = " ".join(" ".join(lines).split())
    if not want or text(root / name).count(want) != 1:
        raise SystemExit(f"ERROR: {root / name}: expected exactly one: {label}")
print(f"CONTRACTS_AND_SPECS_OK=PASS ({len(blocks)} blocks)")

def part(path, name, code):
    lines = [l for l in path.read_text("utf-8").splitlines() if not l.lstrip().startswith("//" if path.suffix == ".rt" else "--")]
    if path.suffix == ".rt":
        starts = [i for i, l in enumerate(lines) if re.match(rf"(pub )?fn {re.escape(name)}\b", l)]
        end = r"\}$"
    else:
        starts = [i for i, l in enumerate(lines) if re.match(rf"(abbrev |unfoldable )?pub {re.escape(name)} :", l)]
        end = r"$"
    if len(starts) != 1:
        raise SystemExit(f"ERROR: {path}: expected exactly one {name}")
    i = j = starts[0]
    while j < len(lines) and not re.match(end, lines[j]):
        j += 1
    body = lines[i:j + 1]
    if code:
        k = [n for n, l in enumerate(body) if l == "{"]
        head = [n for n, l in enumerate(body) if re.match(r"    (requires|ensures)|where$", l)]
        if k and head:
            body = body[:head[0]] + body[k[0]:]
    return " ".join(" ".join(body).split())

for name, other, names in lists["same"]:
    code = names.startswith("code of ")
    names = names.removeprefix("code of ").split(", ")
    for n in names:
        if part(root / name, n, code) != part(Path(other), n, code):
            raise SystemExit(f"ERROR: {n} is not the same in {root / name} and {other}")
    print(f"SAME_TEXT[{name} / {other}]=PASS ({len(names)} {'functions, code only' if code else 'definitions'})")

negs = []
for target, source, original, old, new, proofs, proof in lists["neg"]:
    good = (root / original).read_text("utf-8")
    if good.count(old) != 1 or (root / source).read_text("utf-8") != good.replace(old, new):
        raise SystemExit(f"ERROR: {source} is not {original} with {old!r} -> {new!r}")
    lines = (root / proofs).read_text("utf-8").splitlines()
    is_impl = proof.startswith("impl") and proofs == source
    starts = [i for i, l in enumerate(lines, 1) if (l.startswith(proof) if is_impl else re.match(rf"\s*pub {re.escape(proof)}( \{{\S+\}})? :", l))]
    if len(starts) != 1:
        raise SystemExit(f"ERROR: cannot find the proof {proof}")
    end = r"\}" if is_impl else r"(\s*pub |--|mod |\S+ :)"
    ends = [i for i, l in enumerate(lines, 1) if i > starts[0] and re.match(end, l)]
    negs.append((target, starts[0], (ends or [len(lines) + 1])[0] - 1, proofs, proof))
print(f"NEGATIVE_DIFF_OK=PASS ({len(negs)} sources)")
(work / "bin").write_text("".join(f"{t}\n" for t, in lists["bin"]))
(work / "neg").write_text("".join(" ".join(map(str, n)) + "\n" for n in negs))
for kind in ("inline", "time"):
    (work / kind).write_text("".join(" | ".join(x) + "\n" for x in lists[kind]))
PY

label_of() { case "$1" in //*) echo "$1" ;; *) echo "//$PKG/$1" ;; esac; }
path_of() { local l; l="$(label_of "$1")"; l="${l#//}"; echo "${l/://}"; }

# The full guard also looks at every file of the Bazel cache (about 40 s), so it runs at the start and at the end.
phase0a_guard "${GUARD_DIRS[@]}"

if [ "$PARTIAL" -eq 0 ]; then
# 1. Verified build and run of each program, with an RSS sample every 10 s. Only the first one is cold.
echo 0 > "$WORK/rss"
(
  max_kb=0
  while true; do
    cur_kb="$(ps -eo comm=,rss= | awk '$1 ~ /^(java|bazel|rattle|antt)/ {s+=$2} END {print s+0}')"
    if [ "$cur_kb" -gt "$max_kb" ]; then max_kb="$cur_kb"; echo "$max_kb" > "$WORK/rss"; fi
    sleep 10
  done
) &
SAMPLER_PID=$!
VB_ARGS=()
if [ "$WARM" -eq 1 ]; then VB_ARGS=(--warm); fi
T0="$(date +%s)"
while read -r target; do
  phase0a_guard
  bash "$SCRIPT_DIR/verified_build.sh" "${VB_ARGS[@]}" "$(label_of "$target")" "$(path_of "$target")" < /dev/null
  echo "PROGRAM[$target]=PASS (whole-program verdict, zero axioms, exit code 0)"
  VB_ARGS=(--warm)
done < "$WORK/bin"
T1="$(date +%s)"
stop_sampler
echo "METRIC[${PKG}_build]: elapsed=$((T1 - T0))s peak_combined_rss_kb=$(cat "$WORK/rss")"

fi

# 2. Each negative source must fail in the proving steps, inside the named proof and nowhere else
while read -r target first last proofs proof; do
  phase0a_guard
  rc=0
  taskset -c 0,1 bazel --nohome_rc --nosystem_rc build \
    --disk_cache= --remote_cache= --define checked=off --lockfile_mode=off \
    "//$PKG/$target" > "$WORK/log" 2>&1 < /dev/null || rc=$?
  if [ "$rc" -eq 0 ]; then
    echo "ERROR: negative test $target unexpectedly passed" >&2
    exit 1
  fi
  if ! grep -Eq "Checking the (contracts|theorem) of //$PKG/$target failed" "$WORK/log" \
     || ! python3 - "$WORK/log" "$PKG/$proofs" "$first" "$last" <<'PY'
import re, sys
log, path, first, last = open(sys.argv[1]).read(), sys.argv[2], int(sys.argv[3]), int(sys.argv[4])
places = re.findall(r"^\s*--> (\S+?):(\d+):\d+", log, re.M)
sys.exit(0 if len(places) == 1 and "\nfound 1 error\n" in log and all(p == path and first <= int(n) <= last for p, n in places) else 1)
PY
  then
    tail -n 40 "$WORK/log" >&2
    echo "ERROR: negative test $target did not fail in the proof $proof only" >&2
    exit 1
  fi
  echo "NEGATIVE_TEST[$target]=PASS (rc=$rc, proof $proof, $proofs:$first-$last)"
  grep -E '^error|^\s*-->|^found' "$WORK/log" | cut -c1-300
done < "$WORK/neg"

if [ "$PARTIAL" -eq 1 ]; then
  phase0a_guard "${GUARD_DIRS[@]}"
  echo "CONTRACTS_AND_NEGATIVES[$ID]=PASS (partial, no program runs, machine-code checks or timings)"
  exit 0
fi

# 3. Machine code: the named function holds a multiplication, and calls nothing but the allowed function
while IFS= read -r line; do
  target="${line%% | *}"
  objdump -d --no-show-raw-insn "bazel-bin/$(path_of "$target")" > "$WORK/asm"
  python3 - "$WORK/asm" "$line" <<'PY'
import re, sys
target, function, allowed = sys.argv[2].split(" | ")
parts = re.findall(r"^[0-9a-f]+ <(.*?)>:\n(.*?)(?=^\s*$|\Z)", open(sys.argv[1]).read(), re.M | re.S)
code = [body for name, body in parts if name == function]
if len(code) != 1:
    raise SystemExit(f"ERROR: {target}: expected one {function}")
# Every call and every jump counts. An indirect one names no function, so it is not allowed.
calls = re.findall(r"\t(?:call\S*|j[a-z]+)\s+(.*)", code[0])
out = [c for c in calls if not re.search(rf"<{re.escape(function)}(\+0x[0-9a-f]+)?>", c)]
bad = [c for c in out if not any(c.endswith(f"<{a}>") for a in allowed.split(", "))]
products = len(re.findall(r"\tv?mul[sp]d\s", code[0]))
if bad or not products:
    raise SystemExit(f"ERROR: {target}: {function}: products={products}, calls that are not allowed: {bad}")
print(f"INLINE[{target}]=PASS ({function}: {products} f64 products in it, {len(out)} calls or jumps out of it, all to: {allowed})")
PY
done < "$WORK/inline"

# 4. Time. One core (the first one that taskset allows), one run of each program that does not count, then
#    RUNS turns; in each turn every program runs once, and the order rotates.
if [ -s "$WORK/time" ]; then
  python3 - "$PKG" "$WORK/time" <<'PY'
import os, statistics, sys
root, rows = sys.argv[1], [l.rstrip("\n").split(" | ") for l in open(sys.argv[2])]
os.sched_setaffinity(0, {min(os.sched_getaffinity(0))})
def run(target):
    path = f"bazel-bin/{root}/{target.replace(':', '/')}" if not target.startswith("//") else "bazel-bin/" + target[2:].replace(":", "/")
    pid = os.fork()
    if pid == 0:
        os.execv(path, [path])
    _, status, usage = os.wait4(pid, 0)
    if status != 0:
        raise SystemExit(f"ERROR: {target} ended with status {status}")
    return usage.ru_utime + usage.ru_stime
bad = 0
for runs in dict.fromkeys(int(r[3]) for r in rows):
    group = [r for r in rows if int(r[3]) == runs]
    names = list(dict.fromkeys(n for r in group for n in (r[1], r[0])))
    times = {n: [] for n in names}
    for n in names:
        run(n)
    for i in range(runs):
        k = i % len(names)
        for n in names[k:] + names[:k]:
            times[n].append(run(n))
    for n in names:
        t = times[n]
        print(f"TIME[{n}]: median={statistics.median(t):.6f}s min={min(t):.6f}s max={max(t):.6f}s runs={len(t)}")
    for target, base, limit, _ in group:
        ratio = statistics.median(times[target]) / statistics.median(times[base])
        ok = ratio <= float(limit)
        bad += not ok
        print(f"RATIO[{target} / {base}]={ratio:.4f} limit={limit} {'PASS' if ok else 'FAIL'}")
sys.exit(1 if bad else 0)
PY
fi

phase0a_guard "${GUARD_DIRS[@]}"
echo "S1_DISK: free_4tb_start=$FREE_4TB_START free_4tb_end=$(free_bytes /media/rausa/4TB) free_ssd_start=$FREE_SSD_START free_ssd_end=$(free_bytes /media/rausa/cfdrattle_tc)"
echo "S1_STATUS[$ID]=PASS"
