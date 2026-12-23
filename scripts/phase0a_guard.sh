#!/usr/bin/env bash
# Reusable host-guard helper for Phase 0A (0A-1b..0A-5).
# Checks free bytes on /media/rausa/4TB (>= 30 GiB), canonical .toolchain path,
# symlink targets under Phase 0A directories, and absence of Lean 4.35.0 in ~/.elan.
# Usage: source scripts/phase0a_guard.sh; phase0a_guard [extra_dir ...]

phase0a_guard() {
  local min_free=32212254720
  local avail
  avail="$(df -B1 --output=avail /media/rausa/4TB | tail -n 1 | tr -dc '0-9')"
  if [ -z "$avail" ] || [ "$avail" -lt "$min_free" ]; then
    echo "GUARD FAIL: /media/rausa/4TB free bytes ($avail) < $min_free (30 GiB)" >&2
    return 1
  fi

  local tc_real
  tc_real="$(realpath "$CFD_RATTLE_ROOT/.toolchain")"
  case "$tc_real" in
    /media/rausa/4TB/*) ;;
    *)
      echo "GUARD FAIL: realpath .toolchain ($tc_real) is outside /media/rausa/4TB/" >&2
      return 1
      ;;
  esac

  local dirs=(
    "$TOOLCHAIN_DIR/elan"
    "$TOOLCHAIN_DIR/cache"
    "$TOOLCHAIN_DIR/lake-cache"
    "$TOOLCHAIN_DIR/lean435_small"
    "$TOOLCHAIN_DIR/work_0a1"
  )
  local extra
  for extra in "$@"; do
    dirs+=("$extra")
  done

  local d link target
  for d in "${dirs[@]}"; do
    if [ -d "$d" ]; then
      while IFS= read -r -d '' link; do
        target="$(realpath -m "$link")"
        case "$target" in
          /media/rausa/4TB/*) ;;
          *)
            echo "GUARD FAIL: symlink $link resolves outside /media/rausa/4TB/: $target" >&2
            return 1
            ;;
        esac
      done < <(find "$d" -type l -print0)
    fi
  done

  if [ -e "$HOME/.elan/toolchains/leanprover--lean4---v4.35.0" ]; then
    echo "GUARD FAIL: $HOME/.elan/toolchains/leanprover--lean4---v4.35.0 exists" >&2
    return 1
  fi
}
