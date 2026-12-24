#!/usr/bin/env bash
# Usage: REVIEWER=<codex|claude> scripts/review.sh <ID> <proposal|implementation>
set -euo pipefail

if [ $# -ne 2 ]; then
  echo "Usage: REVIEWER=<codex|claude> $0 <ID> <proposal|implementation>" >&2
  exit 2
fi

ID="$1"
GATE="$2"
REVIEWER="${REVIEWER:-}"

if [ "$GATE" != "proposal" ] && [ "$GATE" != "implementation" ]; then
  echo "error: gate must be 'proposal' or 'implementation' (got '$GATE')" >&2
  exit 2
fi

if [ "$REVIEWER" != "codex" ] && [ "$REVIEWER" != "claude" ]; then
  echo "error: REVIEWER must be 'codex' or 'claude' (got '$REVIEWER')" >&2
  exit 2
fi

REPO_ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
cd "$REPO_ROOT"

RECORD="reviews/${ID}.md"
PROMPT_FILE="reviews/REVIEWER_PROMPT.md"
[ -f "$RECORD" ] || { echo "error: missing record $RECORD" >&2; exit 2; }
[ -f "$PROMPT_FILE" ] || { echo "error: missing prompt $PROMPT_FILE" >&2; exit 2; }

# a. Refuse if working tree is dirty. Reviewed SHA = HEAD.
if [ -n "$(git status --porcelain)" ]; then
  echo "error: working tree is dirty; commit or clean changes before running the gate" >&2
  exit 2
fi
SHA="$(git rev-parse HEAD)"

# b. Compute round number; escalate if > 8.
shopt -s nullglob
existing=(reviews/"${ID}"."${GATE}"-*.md)
shopt -u nullglob
ROUND=$(( ${#existing[@]} + 1 ))
if [ "$ROUND" -gt 8 ]; then
  echo "ESCALATE TO OWNER"
  exit 2
fi

OUT_FILE="reviews/${ID}.${GATE}-${ROUND}.md"
REPLAY_LOG="reviews/${ID}.replay-${ROUND}.log"
NOW="$(date -u +"%Y-%m-%dT%H:%M:%SZ")"

# c. Implementation gate only: run fenced ```check block before calling reviewer.
REPLAY_INFO="none (proposal gate)"
if [ "$GATE" = "implementation" ]; then
  CHECK_SCRIPT="$(mktemp)"
  trap 'rm -f "$CHECK_SCRIPT"' EXIT
  awk '
    /^```check[[:space:]]*$/ { in_block = 1; next }
    /^```[[:space:]]*$/ && in_block { in_block = 0; next }
    in_block { print }
  ' "$RECORD" > "$CHECK_SCRIPT"

  if [ ! -s "$CHECK_SCRIPT" ]; then
    {
      echo "Date: $NOW"
      echo "Reviewer binary: replay-precheck (skipped reviewer)"
      echo "Model: none"
      echo "SHA: $SHA"
      echo ""
      echo "1. ${RECORD}:1 — Missing or empty fenced \`\`\`check block."
      echo "VERDICT: REJECT"
    } > "$OUT_FILE"
    exit 1
  fi

  set +e
  bash -euo pipefail -c 'source "$1" && bash -euo pipefail "$2"' _ "$REPO_ROOT/scripts/env.sh" "$CHECK_SCRIPT" > "$REPLAY_LOG" 2>&1
  REPLAY_RC=$?
  set -e
  if [ "$REPLAY_RC" -ne 0 ]; then
    {
      echo "Date: $NOW"
      echo "Reviewer binary: replay-precheck (skipped reviewer)"
      echo "Model: none"
      echo "SHA: $SHA"
      echo "Replay log: $REPLAY_LOG"
      echo ""
      echo "1. ${REPLAY_LOG}:1 — Replay of fenced \`\`\`check block failed with exit code ${REPLAY_RC}."
      echo "VERDICT: REJECT"
    } > "$OUT_FILE"
    exit 1
  fi
  REPLAY_INFO="$REPLAY_LOG"
fi

# d. Invoke reviewer READ-ONLY from repo root.
RAW_OUT="$(mktemp)"
FULL_PROMPT="$(mktemp)"
trap 'rm -f "${CHECK_SCRIPT:-}" "$RAW_OUT" "$FULL_PROMPT"' EXIT

{
  cat "$PROMPT_FILE"
  echo ""
  echo "Review context:"
  echo "- ID: $ID"
  echo "- Gate: $GATE"
  echo "- Reviewed SHA: $SHA"
  echo "- Replay log: $REPLAY_INFO"
} > "$FULL_PROMPT"

if [ "$REVIEWER" = "codex" ]; then
  REVIEWER_BIN="$(command -v codex-poli)"
  MODEL_NAME="$(awk -F'"' '/^model[[:space:]]*=/ { print $2; exit }' "$HOME/.codex-poli/config.toml" 2>/dev/null || true)"
  MODEL_NAME="${MODEL_NAME:-default (codex-poli)}"
  codex-poli exec \
    -s read-only \
    -c model_reasoning_effort=high \
    -C "$REPO_ROOT" \
    --ephemeral \
    -o "$RAW_OUT" \
    - < "$FULL_PROMPT" >/dev/null
else
  REVIEWER_BIN="$(command -v claude)"
  MODEL_NAME="${CLAUDE_REVIEW_MODEL:-opus}"
  CLAUDE_CONFIG_DIR="$HOME/.claude-personal" claude -p \
    --model "$MODEL_NAME" \
    --no-session-persistence \
    --permission-mode dontAsk \
    --permission-prompts none \
    --disallowedTools "Edit,Write,NotebookEdit" \
    --allowedTools "Read,Glob,Grep,Bash(git log*),Bash(git show*),Bash(git diff*),Bash(git status*),Bash(git ls-tree*),Bash(git cat-file*),Bash(git rev-parse*),Bash(git grep*),Bash(grep *),Bash(ls *),Bash(cat *)" \
    < "$FULL_PROMPT" > "$RAW_OUT"
fi

# b-post. Guard for BOTH reviewers: repo must be untouched except this round's replay log.
POST_HEAD="$(git rev-parse HEAD)"
if [ "$GATE" = "implementation" ]; then
  UNEXPECTED_STATUS="$(git status --porcelain | grep -vxF "?? ${REPLAY_LOG}" || true)"
else
  UNEXPECTED_STATUS="$(git status --porcelain)"
fi
if [ "$POST_HEAD" != "$SHA" ] || [ -n "$UNEXPECTED_STATUS" ]; then
  {
    echo "Date: $NOW"
    echo "Reviewer binary: $REVIEWER_BIN"
    echo "Model: $MODEL_NAME"
    echo "SHA: $SHA"
    echo "---"
    echo "1. repo:0 — reviewer changed the repository (HEAD=${POST_HEAD}, expected=${SHA})."
    echo "VERDICT: REJECT"
  } > "$OUT_FILE"
  exit 1
fi

# e. Save raw reviewer output unedited with header; exit 0 only on exact final VERDICT: ACCEPT.
{
  echo "Date: $NOW"
  echo "Reviewer binary: $REVIEWER_BIN"
  echo "Model: $MODEL_NAME"
  echo "SHA: $SHA"
  echo "---"
  cat "$RAW_OUT"
} > "$OUT_FILE"

LAST_LINE="$(tail -n 1 "$RAW_OUT" | tr -d '\r')"
if [ "$LAST_LINE" = "VERDICT: ACCEPT" ]; then
  exit 0
else
  exit 1
fi
