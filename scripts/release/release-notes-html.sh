#!/usr/bin/env bash
# Convert a GitHub release's notes to the HTML fragment the appcast links to.
# Usage: scripts/release/release-notes-html.sh <tag> <output-file>
# Environment: GITHUB_REPOSITORY; gh, jq and python3 on PATH (gh authenticated through GH_TOKEN).
set -euo pipefail
[ "$#" -eq 2 ] || { echo "usage: $0 <tag> <output-file>" >&2; exit 2; }
TAG="$1"
OUTPUT="$2"
: "${GITHUB_REPOSITORY:?GITHUB_REPOSITORY is required}"
WRAP="$(cd "$(dirname "$0")" && pwd)/wrap-notes-html.py"

BODY="$(gh api "repos/${GITHUB_REPOSITORY}/releases/tags/${TAG}" --jq .body)"
jq -n --arg text "$BODY" --arg repo "$GITHUB_REPOSITORY" '{text:$text,mode:"gfm",context:$repo}' \
  | gh api /markdown --input - | python3 "$WRAP" > "$OUTPUT"
