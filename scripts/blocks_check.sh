#!/usr/bin/env bash
# Phases 1R and 2A: checks one milestone of blocks/, with the rules of scripts/s1_check.sh.
#   blocks_check.sh ID [--warm]
set -euo pipefail
S1_PKG=blocks exec bash "$(dirname "${BASH_SOURCE[0]}")/s1_check.sh" "$@"
