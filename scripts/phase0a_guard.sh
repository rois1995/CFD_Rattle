#!/usr/bin/env bash
# Reusable host-guard helper for Phase 0A (0A-1c..0A-5).
# Checks .toolchain target under /media/rausa/4TB/ or /media/rausa/cfdrattle_tc/,
# free bytes on /media/rausa/cfdrattle_tc (>= 5 GiB when mounted) and /media/rausa/4TB (>= 10 GiB),
# symlink targets under Phase 0A directories, and absence of Lean 4.35.0 in ~/.elan.
# Usage: source scripts/phase0a_guard.sh; phase0a_guard [extra_dir ...]

phase0a_guard() {
  local min_ssd=5368709120
  local min_4tb=10737418240
  local mnt="/media/rausa/cfdrattle_tc"

  if [ -L "$CFD_RATTLE_ROOT/.toolchain" ] && [ ! -e "$CFD_RATTLE_ROOT/.toolchain" ]; then
    echo "GUARD FAIL: .toolchain is a broken symlink (SSD unplugged or $mnt not mounted)" >&2
    return 1
  fi
  if [ ! -d "$CFD_RATTLE_ROOT/.toolchain" ]; then
    echo "GUARD FAIL: $CFD_RATTLE_ROOT/.toolchain is not an accessible directory" >&2
    return 1
  fi

  local tc_real
  tc_real="$(realpath "$CFD_RATTLE_ROOT/.toolchain")"
  case "$tc_real" in
    /media/rausa/4TB/* | /media/rausa/cfdrattle_tc/*) ;;
    *)
      echo "GUARD FAIL: realpath .toolchain ($tc_real) is outside /media/rausa/4TB/ and /media/rausa/cfdrattle_tc/" >&2
      return 1
      ;;
  esac

  local avail_4tb
  avail_4tb="$(df -B1 --output=avail /media/rausa/4TB | tail -n 1 | tr -dc '0-9')"
  if [ -z "$avail_4tb" ] || [ "$avail_4tb" -lt "$min_4tb" ]; then
    echo "GUARD FAIL: /media/rausa/4TB free bytes ($avail_4tb) < $min_4tb (10 GiB)" >&2
    return 1
  fi

  if mountpoint -q "$mnt"; then
    local avail_ssd
    avail_ssd="$(df -B1 --output=avail "$mnt" | tail -n 1 | tr -dc '0-9')"
    if [ -z "$avail_ssd" ] || [ "$avail_ssd" -lt "$min_ssd" ]; then
      echo "GUARD FAIL: $mnt free bytes ($avail_ssd) < $min_ssd (5 GiB)" >&2
      return 1
    fi
  elif [[ "$tc_real" == "$mnt/"* ]]; then
    echo "GUARD FAIL: .toolchain points to $tc_real but $mnt is not mounted" >&2
    return 1
  fi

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

  local d link target list_file
  list_file="$(mktemp)"
  for d in "${dirs[@]}"; do
    if [ -d "$d" ]; then
      if ! find "$d" -type l -print0 > "$list_file"; then
        rm -f "$list_file"
        echo "GUARD FAIL: find failed while scanning symlinks in $d" >&2
        return 1
      fi
      while IFS= read -r -d '' link; do
        target="$(realpath -m "$link")"
        case "$target" in
          /media/rausa/4TB/* | /media/rausa/cfdrattle_tc/*) ;;
          *)
            rm -f "$list_file"
            echo "GUARD FAIL: symlink $link resolves outside allowed roots: $target" >&2
            return 1
            ;;
        esac
      done < "$list_file"
    fi
  done
  rm -f "$list_file"

  if [ -e "$HOME/.elan/toolchains/leanprover--lean4---v4.35.0" ]; then
    echo "GUARD FAIL: $HOME/.elan/toolchains/leanprover--lean4---v4.35.0 exists" >&2
    return 1
  fi
}
