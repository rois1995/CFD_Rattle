#!/usr/bin/env bash
# Phase 0A Lean / Elan / Lake / Mathlib environment isolation on /media/rausa/4TB.
# Loaded only by Phase 0A scripts; leaves scripts/env.sh untouched for Bazel targets.
# Usage: source scripts/env_lean.sh

source "$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)/env.sh"

export ELAN_HOME="$TOOLCHAIN_DIR/elan"
export XDG_CACHE_HOME="$TOOLCHAIN_DIR/cache"
export MATHLIB_CACHE_DIR="$TOOLCHAIN_DIR/cache/mathlib"
export LAKE_CACHE_DIR="$TOOLCHAIN_DIR/lake-cache"

mkdir -p "$ELAN_HOME" "$XDG_CACHE_HOME" "$MATHLIB_CACHE_DIR" "$LAKE_CACHE_DIR"

export PATH="$TOOLCHAIN_DIR/bin:$ELAN_HOME/bin:$CARGO_HOME/bin:$PATH"
