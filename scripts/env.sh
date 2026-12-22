#!/usr/bin/env bash
# Source this file to configure the local 4TB toolchain and cache environment for CFD_Rattle.
# Usage: source scripts/env.sh

export CFD_RATTLE_ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
export TOOLCHAIN_DIR="$CFD_RATTLE_ROOT/.toolchain"

export RUSTUP_HOME="$TOOLCHAIN_DIR/rustup"
export CARGO_HOME="$TOOLCHAIN_DIR/cargo"
export BAZELISK_HOME="$TOOLCHAIN_DIR/bazelisk"
export BAZEL_OUTPUT_USER_ROOT="$TOOLCHAIN_DIR/bazel-cache"
export TMPDIR="$TOOLCHAIN_DIR/tmp"

mkdir -p "$TOOLCHAIN_DIR/bin" "$RUSTUP_HOME" "$CARGO_HOME" "$BAZELISK_HOME" "$BAZEL_OUTPUT_USER_ROOT" "$TMPDIR"

export PATH="$TOOLCHAIN_DIR/bin:$CARGO_HOME/bin:$PATH"

# Concurrency guardrail (max 2 concurrent jobs)
export JOBS="${JOBS:-2}"
export CARGO_BUILD_JOBS="${CARGO_BUILD_JOBS:-2}"
export OMP_NUM_THREADS=1
export OPENBLAS_NUM_THREADS=1
export MKL_NUM_THREADS=1
