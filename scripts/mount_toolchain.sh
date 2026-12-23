#!/usr/bin/env bash
# Idempotent mount / verification helper for the SSD ext4 loop image backing .toolchain.
# Usage:
#   scripts/mount_toolchain.sh          # mount if not already mounted; verify /media/rausa/cfdrattle_tc
#   scripts/mount_toolchain.sh --check  # mount nothing; verify .toolchain -> /media/rausa/cfdrattle_tc/ (ext4)
set -euo pipefail

REPO_ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
IMG="/media/rausa/Extreme SSD/cfd_rattle_toolchain.img"
MNT="/media/rausa/cfdrattle_tc"

check_mounted_ext4() {
  if ! mountpoint -q "$MNT"; then
    echo "ERROR: $MNT is not mounted (run scripts/mount_toolchain.sh after connecting the SSD)" >&2
    return 1
  fi
  local fstype
  fstype="$(findmnt -n -o FSTYPE --target "$MNT")"
  if [ "$fstype" != "ext4" ]; then
    echo "ERROR: $MNT filesystem is '$fstype', expected 'ext4'" >&2
    return 1
  fi
}

if [ "${1:-}" = "--check" ]; then
  if [ -L "$REPO_ROOT/.toolchain" ] && [ ! -e "$REPO_ROOT/.toolchain" ]; then
    echo "ERROR: .toolchain is a broken symlink (SSD unplugged or $MNT not mounted)" >&2
    exit 1
  fi
  if [ ! -d "$REPO_ROOT/.toolchain" ]; then
    echo "ERROR: $REPO_ROOT/.toolchain is not an accessible directory" >&2
    exit 1
  fi
  check_mounted_ext4
  TC_REAL="$(realpath "$REPO_ROOT/.toolchain")"
  case "$TC_REAL" in
    "$MNT/"*) ;;
    *)
      echo "ERROR: realpath .toolchain ($TC_REAL) is not under $MNT/" >&2
      exit 1
      ;;
  esac
  echo "OK: .toolchain -> $TC_REAL (ext4 at $MNT)"
  exit 0
fi

if [ $# -ne 0 ]; then
  echo "Usage: $0 [--check]" >&2
  exit 2
fi

if ! mountpoint -q "$MNT"; then
  if [ ! -f "$IMG" ]; then
    echo "ERROR: loop image not found: $IMG (is /media/rausa/Extreme SSD connected?)" >&2
    exit 1
  fi
  LOOP_DEV="$(losetup -j "$IMG" -O NAME --noheadings | head -n 1 || true)"
  if [ -z "$LOOP_DEV" ]; then
    LOOP_OUT="$(udisksctl loop-setup --no-user-interaction -f "$IMG")"
    LOOP_DEV="$(echo "$LOOP_OUT" | sed -n 's/.*as \(\/dev\/loop[0-9]*\).*/\1/p')"
    if [ -z "$LOOP_DEV" ]; then
      echo "ERROR: could not parse loop device from udisksctl output: $LOOP_OUT" >&2
      exit 1
    fi
  fi
  udisksctl mount --no-user-interaction -b "$LOOP_DEV"
fi

check_mounted_ext4
echo "Mounted $MNT (ext4)"
