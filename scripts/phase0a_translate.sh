#!/usr/bin/env bash
# Shared selective Lean-to-AnTT translation and checking helper for Phase 0A.
# Usage:
#   bash scripts/phase0a_translate.sh <CHECKOUT_DIR> <WORK_DIR> \
#     [--extra-lean-dir <dir>] --imports mod1,mod2,... --roots root1,root2,... [--check-conservative]
set -euo pipefail

if [ $# -lt 6 ]; then
  echo "Usage: $0 <CHECKOUT_DIR> <WORK_DIR> [--extra-lean-dir <dir>] --imports m1,m2 --roots r1,r2 [--check-conservative]" >&2
  exit 2
fi

CO="$1"
WORK="$2"
shift 2

IMPORTS_CSV=""
ROOTS_CSV=""
EXTRA_LEAN_DIR=""
CHECK_CONSERVATIVE=0
while [ $# -gt 0 ]; do
  case "$1" in
    --imports) IMPORTS_CSV="$2"; shift 2 ;;
    --roots) ROOTS_CSV="$2"; shift 2 ;;
    --extra-lean-dir) EXTRA_LEAN_DIR="$2"; shift 2 ;;
    --check-conservative) CHECK_CONSERVATIVE=1; shift ;;
    *) echo "ERROR: unknown argument: $1" >&2; exit 2 ;;
  esac
done

if [ -z "$IMPORTS_CSV" ] || [ -z "$ROOTS_CSV" ]; then
  echo "ERROR: --imports and --roots are required" >&2
  exit 2
fi

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
REPO_ROOT="$(cd "$SCRIPT_DIR/.." && pwd)"
cd "$REPO_ROOT"

source "$SCRIPT_DIR/env.sh"
source "$SCRIPT_DIR/env_lean.sh"
source "$SCRIPT_DIR/phase0a_guard.sh"

ANTT_DIR="$REPO_ROOT/rattle/antt"
TR_DIR="$TOOLCHAIN_DIR/translator_copy"
TR_TARGET="$TOOLCHAIN_DIR/tr-target"
GUARD_DIRS=("$CO" "$WORK" "$TR_DIR" "$TR_TARGET")

phase0a_guard "${GUARD_DIRS[@]}"

# Verify antt / antt-core come from .toolchain/bin and not rattle/antt/target/release
for bin in antt antt-core; do
  if [ -e "$ANTT_DIR/target/release/$bin" ]; then
    echo "ERROR: $ANTT_DIR/target/release/$bin exists (must stay outside rattle/)" >&2
    exit 1
  fi
  resolved="$(command -v "$bin" || true)"
  if [ "$resolved" != "$TOOLCHAIN_DIR/bin/$bin" ]; then
    echo "ERROR: $bin resolved to '$resolved', expected '$TOOLCHAIN_DIR/bin/$bin'" >&2
    exit 1
  fi
done

free_bytes() {
  df -B1 --output=avail "$1" | tail -n 1 | tr -dc '0-9'
}

run_timed() {
  local label="$1"
  local log_file="$2"
  shift 2
  local t0 t1 elapsed rss
  t0="$(date +%s)"
  local rc=0
  /usr/bin/time -v "$@" > "$log_file" 2>&1 || rc=$?
  t1="$(date +%s)"
  elapsed=$((t1 - t0))
  rss="$(grep -m1 'Maximum resident set size' "$log_file" | awk -F: '{gsub(/[^0-9]/,"",$2); print $2}')"
  if [ -z "$rss" ] || ! [[ "$rss" =~ ^[0-9]+$ ]] || [ "$rss" -le 0 ]; then
    echo "ERROR: missing or unparseable peak RSS in $log_file for $label" >&2
    return 1
  fi
  echo "METRIC[$label]: elapsed=${elapsed}s peak_rss_kb=${rss} rc=${rc}"
  return "$rc"
}

FREE_4TB_START="$(free_bytes /media/rausa/4TB)"
FREE_SSD_START="$(free_bytes /media/rausa/cfdrattle_tc)"

# 1. Prepare clean translator_copy from pinned upstream rattle/antt/mathlib/tools
phase0a_guard "${GUARD_DIRS[@]}"
rm -rf "$TR_DIR"
mkdir -p "$TR_DIR"
cp -rL "$ANTT_DIR/mathlib/tools/translate/." "$TR_DIR/"
cp "$ANTT_DIR/mathlib/tools/check.py" "$TR_DIR/check.py"

cat > "$TR_DIR/base/src/Base/Prop.antt" <<'EOF'
pub from coded.Prop use
    El, El-prop, Prf, Refuted, iff_of_eq, prf, propext, Ω, Ω_set as Ω-set,
    Ω_to_bool as Ω-to_bool, Ω_to_bool_inj as Ω-to_bool-inj, ⟪◌⟫
pub from coded.Prop.Prf use
    of_trunc as Prf-of_trunc, out as Prf-out, rec as Prf-rec, trunc as Prf-trunc
EOF

cat > "$TR_DIR/base/src/Base/Iter.antt" <<'EOF'
pub from coded.Sets.Iter use
    Coded, El∞, El⁰, El⁰-coded, IsEmb, IsIter, V∞, V⁰, V⁰-out, V⁰-set, by_paths,
    code_emb, elem, elem∞, elem∞-iter, elem_inj as elem-inj, lift⁰,
    lift⁰_inj as lift⁰-inj, member, sup⁰
pub from coded.Sets.Iter.Coded use
    to_path as Coded→path, set as Coded→set
pub from coded.Sets.Iter.Id use
    of_path as path→Id, prop as Id-prop, to_path as Id→path
EOF

cat > "$TR_DIR/base/src/Base/Choice.antt" <<'EOF'
from Prim.Axiom use ac
pub from coded.Choice use Eps, eps
from ml.Base.Codes use U, U-coded, of_prop, Σ_coded
from ml.Base.Iter use Coded→set
from std.Logic use ∥∥₁_map

pub eps_exists {ℓ} : ∥ Eps {ℓ} ∥₁
eps_exists =
    ∥∥₁_map
      (ac ((A : U {ℓ}) × ∥ A.carrier ∥₁) (Coded→set (Σ_coded ⦃b = λ _. of_prop squash₁⦄))
        (λ x. x.0.carrier) (λ x. Coded→set x.0.coded) λ x. x.1)
      λ f. record { pick = λ α ⦃c⦄ h. f (record { carrier = α; coded = c }, h) }
EOF

python3 - "$TR_DIR/check.py" <<'PY'
import sys
from pathlib import Path

p = Path(sys.argv[1])
src = p.read_text("utf-8")

repls = [
    (
        'CHOICE = "coded.Choice" if OVER else "ml.Base.Choice"',
        'CHOICE = "coded.Choice"',
    ),
    (
        'self.mounts = {"std": str(antt / "lib"), "native": str(antt / "lib/native")}',
        'self.mounts = {\n            "std": str(antt / "lib"),\n            "native": str(antt / "lib/native"),\n            "coded": str(work / "coded"),\n        }\n        self.antt_dir = antt',
    ),
    (
        '        else:\n            base = TOP / "tools/translate/base/src"\n            shutil.copytree(base / "Base", self.tree / "src/Base")\n            shutil.copy(base / "Base.antt", self.tree / "src")',
        '        else:\n            clear(self.work / "coded")\n            shutil.copytree(self.antt_dir / "mathlib/coded/src", self.work / "coded/src")\n            self.project(self.work / "coded", "coded", {"std": self.mounts["std"]})\n            base = Path(__file__).resolve().parent / "base/src"\n            shutil.copytree(base / "Base", self.tree / "src/Base")\n            shutil.copy(base / "Base.antt", self.tree / "src")',
    ),
]
for old, new in repls:
    if old not in src:
        raise SystemExit(f"ERROR: expected snippet not found in check.py: {old!r}")
    src = src.replace(old, new, 1)
p.write_text(src, "utf-8")
PY

# Wipe WORK fresh after guard (restrict WORK to .toolchain/work_* to prevent accidental deletion)
phase0a_guard "${GUARD_DIRS[@]}"
WORK_REAL="$(realpath -m "$WORK")"
TC_REAL="$(realpath "$TOOLCHAIN_DIR")"
case "$WORK_REAL" in
  "$TC_REAL"/work_*) ;;
  *) echo "ERROR: WORK ($WORK_REAL) must be a dedicated scratch directory under $TC_REAL/work_*" >&2; exit 1 ;;
esac
rm -rf "$WORK"
mkdir -p "$WORK/lean" "$WORK/out" "$WORK/logs"

# 2. Verify adapted base passes antt check
BASE_CHECK_DIR="$WORK/base_check"
mkdir -p "$BASE_CHECK_DIR/coded" "$BASE_CHECK_DIR/ml/src" "$BASE_CHECK_DIR/cache"
cp -r "$ANTT_DIR/mathlib/coded/src" "$BASE_CHECK_DIR/coded/src"
cat > "$BASE_CHECK_DIR/coded/antt-project.json" <<EOF
{"name": "coded", "mounts": {"std": "$ANTT_DIR/lib"}, "native-extensions": ["nat"], "axioms": ["Prim.Axiom.ac", "Prim.Axiom.lem", "coded.Choice.eps"]}
EOF
cp -r "$TR_DIR/base/src/Base" "$BASE_CHECK_DIR/ml/src/Base"
cp "$TR_DIR/base/src/Base.antt" "$BASE_CHECK_DIR/ml/src/Base.antt"
cat > "$BASE_CHECK_DIR/ml/src/Lib.antt" <<'EOF'
pub mod Base
EOF
cat > "$BASE_CHECK_DIR/ml/antt-project.json" <<EOF
{"name": "ml", "mounts": {"std": "$ANTT_DIR/lib", "native": "$ANTT_DIR/lib/native", "coded": "$BASE_CHECK_DIR/coded"}, "native-extensions": ["nat"], "axioms": ["Prim.Axiom.ac", "Prim.Axiom.lem", "coded.Choice.eps"]}
EOF

if ! run_timed "base_check" "$WORK/logs/base_check.log" \
  env ANTT_CACHE_DIR="$BASE_CHECK_DIR/cache" TERM=dumb \
  antt check -j "${JOBS:-2}" --memory-limit 8GiB "$BASE_CHECK_DIR/ml/src"; then
  cat "$WORK/logs/base_check.log"
  echo "ERROR: adapted base failed antt check" >&2
  exit 1
fi
rm -rf "$BASE_CHECK_DIR"

# 3. Build tr in .toolchain/tr-target
phase0a_guard "${GUARD_DIRS[@]}"
if ! run_timed "build_tr" "$WORK/logs/build_tr.log" \
  cargo build --release --offline --manifest-path "$TR_DIR/Cargo.toml" --target-dir "$TR_TARGET"; then
  cat "$WORK/logs/build_tr.log"
  echo "ERROR: cargo build tr failed" >&2
  exit 1
fi

# 4. Build Dump.lean and TrOv.olean with the checkout's Lean toolchain
LEAN_SYSROOT="$(cd "$CO" && lean --print-prefix)"
LEAN_BIN="$LEAN_SYSROOT/bin/lean"
LEAN_PATH="$WORK/lean:$CO/.lake/build/lib/lean"
if [ -n "$EXTRA_LEAN_DIR" ]; then
  LEAN_PATH="$EXTRA_LEAN_DIR:$LEAN_PATH"
fi
for p in "$CO"/.lake/packages/*/; do
  LEAN_PATH+=":${p}.lake/build/lib/lean"
done
export LEAN_SYSROOT LEAN_PATH LEAN_STACK_SIZE_KB=2000000 TR_THREADS="${JOBS:-2}"

phase0a_guard "${GUARD_DIRS[@]}"
if ! run_timed "build_dump_trov" "$WORK/logs/build_dump_trov.log" bash -euo pipefail -c "
  (cd '$TR_DIR/lean' && '$LEAN_BIN' -c '$WORK/lean/Dump.c' Dump.lean && '${LEAN_BIN}c' -O2 -o '$WORK/lean/dump' '$WORK/lean/Dump.c' dump.c)
  rm -rf '$WORK/base'
  cp -rL '$TR_DIR/base' '$WORK/base'
  (cd '$WORK/base' && '$LEAN_BIN' -o '$WORK/lean/TrOv.olean' TrOv.lean)
"; then
  cat "$WORK/logs/build_dump_trov.log"
  echo "ERROR: Dump.lean or TrOv.lean build failed" >&2
  exit 1
fi

IFS=',' read -r -a IMPORTS <<< "$IMPORTS_CSV"
IFS=',' read -r -a ROOTS <<< "$ROOTS_CSV"

DUMP_ARGS=()
for m in "${IMPORTS[@]}"; do
  DUMP_ARGS+=(-i "$m")
done
for r in "${ROOTS[@]}"; do
  DUMP_ARGS+=(-r "$r")
done

# 5. Dump overrides + selected dependency closure
phase0a_guard "${GUARD_DIRS[@]}"
if ! run_timed "dump" "$WORK/logs/dump.log" bash -euo pipefail -c "
  '$WORK/lean/dump' '$WORK/overrides.dump' -a TrOv
  '$WORK/lean/dump' '$WORK/lean.dump' $(printf '%q ' "${DUMP_ARGS[@]}")
"; then
  cat "$WORK/logs/dump.log"
  echo "ERROR: dump failed" >&2
  exit 1
fi
grep -E 'modules, .* constants|constants, .* nodes' "$WORK/logs/dump.log" || true

# 6. Translate
phase0a_guard "${GUARD_DIRS[@]}"
if ! run_timed "translate" "$WORK/logs/translate.log" \
  env TR_OV="$WORK/overrides.dump" "$TR_TARGET/release/tr" run "$WORK/lean.dump" "$WORK/out" "$WORK/base" "${ROOTS[@]}"; then
  cat "$WORK/logs/translate.log"
  echo "ERROR: tr run failed" >&2
  exit 1
fi
grep -E '^tr: ' "$WORK/logs/translate.log" || true

# 7. Check with adapted check.py (antt + antt-core --kernel both)
phase0a_guard "${GUARD_DIRS[@]}"
if ! run_timed "check" "$WORK/logs/check.log" \
  python3 "$TR_DIR/check.py" "$WORK" "$ANTT_DIR" "${ROOTS[@]}"; then
  cat "$WORK/logs/check.log"
  echo "ERROR: check.py failed" >&2
  exit 1
fi

if ! grep -q '^PASSED:' "$WORK/logs/check.log"; then
  cat "$WORK/logs/check.log"
  echo "ERROR: missing PASSED: line in check.py output" >&2
  exit 1
fi
grep -E '^PASSED:|declarations are kept' "$WORK/logs/check.log"

if [ -s "$WORK/out/fail.tsv" ]; then
  echo "ERROR: out/fail.tsv is non-empty:" >&2
  head -n 20 "$WORK/out/fail.tsv" >&2
  exit 1
fi
if [ -s "$WORK/left-out.tsv" ]; then
  echo "ERROR: left-out.tsv is non-empty:" >&2
  head -n 20 "$WORK/left-out.tsv" >&2
  exit 1
fi

# 8. Strict axiom policy check on statements/axioms.txt
AXIOMS_FILE="$WORK/statements/axioms.txt"
if [ ! -s "$AXIOMS_FILE" ]; then
  echo "ERROR: $AXIOMS_FILE is missing or empty" >&2
  exit 1
fi
python3 - "$AXIOMS_FILE" <<'PY'
import re, sys
from pathlib import Path

allowed = {"Prim.Axiom.ac", "Prim.Axiom.lem", "coded.Choice.eps"}
lines = Path(sys.argv[1]).read_text("utf-8").splitlines()
found = []
for idx, line in enumerate(lines, 1):
    if line.startswith("axiom "):
        m = re.match(r'^axiom "([^"]+)"', line)
        if not m:
            raise SystemExit(f"ERROR: unparseable axiom line {idx}: {line!r}")
        name = m.group(1)
        if name not in allowed:
            raise SystemExit(f"ERROR: disallowed axiom {name!r} at line {idx}")
        found.append(name)
if not found:
    raise SystemExit("ERROR: no axiom lines found in axioms.txt")
print("AXIOMS_VERIFIED:", sorted(set(found)))
PY

# 9. Per-root antt-core --hashes --kernel proved --show attribution
phase0a_guard "${GUARD_DIRS[@]}"
python3 - "$WORK" "${ROOTS[@]}" <<'PY'
import glob, json, subprocess, sys
from pathlib import Path

work = Path(sys.argv[1])
roots = sys.argv[2:]
lean_to_antt = {}
for p in sorted(glob.glob(str(work / "out/draft/*.jsonl"))):
    with open(p, encoding="utf-8") as f:
        mod = json.loads(next(f))["module"]
        for line in f:
            d = json.loads(line)
            if d.get("lean") in roots:
                lean_to_antt[d["lean"]] = f"ml.{mod}.{d['name']}"

for r in roots:
    if r not in lean_to_antt:
        raise SystemExit(f"ERROR: root {r} not found in drafts")
    antt_name = lean_to_antt[r]
    cmd = [
        "antt-core", "--hashes", "--kernel", "proved",
        "-j", "2", "--memory-limit", "8GiB", "--step-limit", "500000000",
        "--arena-nodes", "1073741823",
        "--allow-native-ext", "nat",
        "--allow-axioms", "Prim.Axiom.ac,Prim.Axiom.lem,coded.Choice.eps",
        "--show", antt_name,
        str(work / "cache"),
    ]
    proc = subprocess.run(cmd, capture_output=True, text=True)
    if proc.returncode != 0:
        print(proc.stdout[-1000:], proc.stderr[-1000:], file=sys.stderr)
        raise SystemExit(f"ERROR: antt-core --hashes --show failed for {r} ({antt_name})")
    rests = [ln for ln in proc.stdout.splitlines() if ln.startswith("-- it rests on")]
    if not rests:
        raise SystemExit(f"ERROR: missing '-- it rests on' line for {r} ({antt_name})")
    print(f"ATTRIBUTION[{r}] -> {antt_name}: {rests[-1]}")
PY

# 10. Optional CFDLean.Conservative draft & separate reachability check
if [ "$CHECK_CONSERVATIVE" -eq 1 ]; then
  python3 - "$WORK" <<'PY'
import glob, json, sys
from collections import deque
from pathlib import Path

work = Path(sys.argv[1])
by_id = {}
lean_to_ids = {}
for p in sorted(glob.glob(str(work / "out/draft/*.jsonl"))):
    with open(p, encoding="utf-8") as f:
        mod = json.loads(next(f))["module"]
        for line in f:
            d = json.loads(line)
            key = f"ml.{mod}.{d['name']}"
            uses = {f"{u[1]}.{u[0]}" for u in d.get("uses", []) + d.get("term_uses", []) if u[1].startswith("ml.")}
            by_id[key] = (d["lean"], d["kind"], d["name"], uses)
            if d.get("lean"):
                lean_to_ids.setdefault(d["lean"], []).append(key)

cons_ids = lean_to_ids.get("CFDLean.Conservative", [])
if len(cons_ids) != 1:
    raise SystemExit(f"ERROR: expected 1 draft for CFDLean.Conservative, found {cons_ids}")
cons_key = cons_ids[0]
_, kind, name, _ = by_id[cons_key]
if kind != "data" or name != "Conservative":
    raise SystemExit(f"ERROR: unexpected CFDLean.Conservative metadata: kind={kind}, name={name}")

def reaches(src_lean, target_key):
    src_ids = lean_to_ids.get(src_lean, [])
    if len(src_ids) != 1:
        raise SystemExit(f"ERROR: expected 1 draft for {src_lean}, found {src_ids}")
    seen = set(src_ids)
    q = deque(src_ids)
    while q:
        cur = q.popleft()
        if cur == target_key:
            return True
        if cur in by_id:
            for nxt in by_id[cur][3]:
                if nxt not in seen:
                    seen.add(nxt)
                    q.append(nxt)
    return False

for root in ("CFDLean.physicalFlux", "CFDLean.Euler1D.step_admissible"):
    if not reaches(root, cons_key):
        raise SystemExit(f"ERROR: {cons_key} not reachable from {root}")
print(f"CONSERVATIVE_CHECK=PASS ({cons_key}, kind={kind}, reachable from both CFDLean.physicalFlux and CFDLean.Euler1D.step_admissible)")
PY
fi

phase0a_guard "${GUARD_DIRS[@]}"
FREE_4TB_END="$(free_bytes /media/rausa/4TB)"
FREE_SSD_END="$(free_bytes /media/rausa/cfdrattle_tc)"
WORK_BYTES="$(du -sb "$WORK" | awk '{print $1}')"
echo "DISK_BYTES: work=$WORK_BYTES free_4tb_start=$FREE_4TB_START free_4tb_end=$FREE_4TB_END free_ssd_start=$FREE_SSD_START free_ssd_end=$FREE_SSD_END"
echo "TRANSLATE_STATUS=PASS"
