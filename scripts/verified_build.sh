#!/usr/bin/env bash
# Shared clean-cache, 2-core verified-build runner for CFD_Rattle milestones.
# Usage: scripts/verified_build.sh <bazel_target> <binary_relpath>
# Prerequisite: `source scripts/env.sh` (or this script sources it automatically).
set -euo pipefail

if [ $# -ne 2 ]; then
  echo "Usage: $0 <bazel_target> <binary_relpath>" >&2
  exit 2
fi

TARGET="$1"
BIN_REL="$2"

REPO_ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
cd "$REPO_ROOT"

source "$REPO_ROOT/scripts/env.sh"

test -x rattle/rattle/build/rattle

taskset -c 0,1 bazel --nohome_rc --nosystem_rc shutdown
taskset -c 0,1 bazel --nohome_rc --nosystem_rc clean

BUILD_LOG="$(mktemp)"
trap 'rm -f "$BUILD_LOG"' EXIT

taskset -c 0,1 bazel --nohome_rc --nosystem_rc build \
  --disk_cache= --remote_cache= --define checked=off --lockfile_mode=off \
  "$TARGET" 2>&1 | tee "$BUILD_LOG"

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

taskset -c 0,1 "bazel-bin/${BIN_REL}"
