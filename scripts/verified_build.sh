#!/usr/bin/env bash
# Shared verified-build runner for CFD_Rattle milestones (2-core).
# Usage: scripts/verified_build.sh [--warm] [--allow-axioms a1,a2,...] <bazel_target> <binary_relpath>
# With --warm: skips `bazel shutdown` and `bazel clean`; all other checks are identical.
# Without --warm: performs a full cold clean rebuild under taskset -c 0,1.
# Without --allow-axioms: enforces strict zero-axiom verdict (test ! -e .verdict.axioms).
# With --allow-axioms: validates <csv> is a subset of PROPOSAL.md §4.5
#   {Prim.Axiom.ac, Prim.Axiom.lem, coded.Choice.eps}, enforces .verdict.axioms exists
#   and lists only axioms in <csv>, and rejects any disallowed axiom name in the build log.
set -euo pipefail

WARM=0
ALLOW_AXIOMS=""
while [ $# -gt 0 ]; do
  case "$1" in
    --warm)
      WARM=1
      shift
      ;;
    --allow-axioms)
      if [ $# -lt 2 ] || [ -z "$2" ]; then
        echo "error: --allow-axioms requires a non-empty comma-separated list" >&2
        exit 2
      fi
      ALLOW_AXIOMS="$2"
      shift 2
      ;;
    --)
      shift
      break
      ;;
    -*)
      echo "error: unknown flag: $1" >&2
      exit 2
      ;;
    *)
      break
      ;;
  esac
done

if [ $# -ne 2 ]; then
  echo "Usage: $0 [--warm] [--allow-axioms a1,a2,...] <bazel_target> <binary_relpath>" >&2
  exit 2
fi

TARGET="$1"
BIN_REL="$2"

if [ -n "$ALLOW_AXIOMS" ]; then
  python3 - "$ALLOW_AXIOMS" <<'PY'
import sys
policy = {"Prim.Axiom.ac", "Prim.Axiom.lem", "coded.Choice.eps"}
items = [x.strip() for x in sys.argv[1].split(",") if x.strip()]
if not items:
    raise SystemExit("error: --allow-axioms list is empty")
bad = [x for x in items if x not in policy]
if bad:
    raise SystemExit(f"error: axioms outside PROPOSAL.md §4.5 policy: {bad}")
PY
fi

REPO_ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
cd "$REPO_ROOT"

source "$REPO_ROOT/scripts/env.sh"

test -x rattle/rattle/build/rattle

if [ "$WARM" -eq 0 ]; then
  taskset -c 0,1 bazel --nohome_rc --nosystem_rc shutdown
  taskset -c 0,1 bazel --nohome_rc --nosystem_rc clean
fi

BUILD_LOG="$(mktemp)"
trap 'rm -f "$BUILD_LOG"' EXIT

taskset -c 0,1 bazel --nohome_rc --nosystem_rc build \
  --disk_cache= --remote_cache= --define checked=off --lockfile_mode=off \
  "$TARGET" 2>&1 | tee "$BUILD_LOG"

if [ -z "$ALLOW_AXIOMS" ]; then
  set +e
  grep -Eiq '(this verdict is conditional|may use these axioms|Prim\.Axiom\.|coded\.Choice\.|axioms?:)' "$BUILD_LOG"
  ax_rc=$?
  set -e
  if [ "$ax_rc" -eq 0 ]; then
    echo "error: conditional verdict or axiom reported in build log" >&2
    exit 1
  elif [ "$ax_rc" -ne 1 ]; then
    exit "$ax_rc"
  fi

  test -x "bazel-bin/${BIN_REL}"
  test -x "bazel-bin/${BIN_REL}.verdict"
  test ! -e "bazel-bin/${BIN_REL}.verdict.axioms"
else
  test -x "bazel-bin/${BIN_REL}"
  test -x "bazel-bin/${BIN_REL}.verdict"
  test -s "bazel-bin/${BIN_REL}.verdict.axioms"

  python3 - "$ALLOW_AXIOMS" "bazel-bin/${BIN_REL}.verdict.axioms" "$BUILD_LOG" <<'PY'
import re, sys
from pathlib import Path

policy = {"Prim.Axiom.ac", "Prim.Axiom.lem", "coded.Choice.eps"}
allowed = {x.strip() for x in sys.argv[1].split(",") if x.strip()}
if not allowed.issubset(policy):
    raise SystemExit(f"error: allowed axioms {sorted(allowed)} exceed policy {sorted(policy)}")

ax_path = Path(sys.argv[2])
raw_lines = ax_path.read_text("utf-8").splitlines()
found = set()
for idx, raw in enumerate(raw_lines, 1):
    ln = raw.strip()
    if not ln:
        continue
    if ln == "this verdict is conditional: its proofs may use these axioms":
        continue
    m = re.match(r'^axiom\s+([A-Za-z0-9_.-]+),\s+in\s+', ln) or re.match(r'^axiom\s+"([^"]+)"\s+', ln)
    if not m:
        raise SystemExit(f"error: unparseable line {idx} in {ax_path}: {ln!r}")
    name = m.group(1)
    if name not in allowed:
        raise SystemExit(f"error: disallowed axiom {name!r} in {ax_path} (allowed: {sorted(allowed)})")
    found.add(name)
if not found:
    raise SystemExit(f"error: no axiom entries found in {ax_path}")

allowed_types = {
    "Prim.Axiom.lem": "Prim.Axiom.Lem",
    "Prim.Axiom.ac": "Prim.Axiom.Ac",
    "coded.Choice.eps": "coded.Choice.Eps",
}
allowed_log_tokens = allowed | {allowed_types[a] for a in allowed if a in allowed_types}
log_text = Path(sys.argv[3]).read_text("utf-8", errors="replace")
for idx, raw in enumerate(log_text.splitlines(), 1):
    ln = raw.strip()
    m = re.match(r'^axiom\s+([A-Za-z0-9_.-]+),\s+in\s+', ln) or re.match(r'^axiom\s+"([^"]+)"\s+', ln)
    if m and m.group(1) not in allowed:
        raise SystemExit(f"error: disallowed axiom {m.group(1)!r} on build log line {idx} (allowed: {sorted(allowed)})")
    for m2 in re.finditer(r'\b(?:Prim\.Axiom\.[A-Za-z0-9_]+|coded\.Choice\.[A-Za-z0-9_]+|ml\.Base\.Choice\.[A-Za-z0-9_]+)\b', ln):
        tok = m2.group(0)
        if tok not in allowed_log_tokens:
            raise SystemExit(f"error: disallowed axiom token {tok!r} on build log line {idx} (allowed: {sorted(allowed)})")

print(f"VERDICT_AXIOMS_OK: {sorted(found)}")
PY
fi

taskset -c 0,1 "bazel-bin/${BIN_REL}"
