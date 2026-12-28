#!/usr/bin/env bash
# Zip the app for Sparkle, EdDSA-sign it and print the GITHUB_ENV lines the workflows need.
# Usage: scripts/release/sign-update.sh <app-path> <zip-path> [ENV_PREFIX]
# Environment:
#   SPARKLE_PRIVATE_KEY  required; never printed
#   RUNNER_TEMP          optional; holds the Sparkle tools and the temporary key (removed on exit)
set -euo pipefail
[ "$#" -ge 2 ] && [ "$#" -le 3 ] || { echo "usage: $0 <app-path> <zip-path> [ENV_PREFIX]" >&2; exit 2; }
APP_PATH="$1"
ZIP="$2"
PREFIX="${3:-}"
: "${SPARKLE_PRIVATE_KEY:?SPARKLE_PRIVATE_KEY is required}"
cd "$(dirname "$0")/../.."

scripts/release/make-update-zip.sh "$APP_PATH" "$ZIP"

WORK="${RUNNER_TEMP:-$(mktemp -d)}"
cleanup() {
  rm -f "$WORK/sparkle.key"
  [ -n "${RUNNER_TEMP:-}" ] || rm -rf "$WORK"
}
trap cleanup EXIT

BIN="$(scripts/release/fetch-sparkle-tools.sh "$WORK/sparkle")"
KEY="$WORK/sparkle.key"
umask 077
printf '%s' "$SPARKLE_PRIVATE_KEY" > "$KEY"
SIG="$("$BIN/sign_update" --ed-key-file "$KEY" "$ZIP")"
rm -f "$KEY"
SIG_VALUE="$(sed -n 's/.*sparkle:edSignature="\([^"]*\)".*/\1/p' <<<"$SIG")"
[ -n "$SIG_VALUE" ] || { echo "::error::could not read edSignature from sign_update output" >&2; exit 1; }

echo "${PREFIX}ZIP=$ZIP"
echo "${PREFIX}SIGNATURE=$SIG_VALUE"
echo "${PREFIX}LENGTH=$(stat -f%z "$ZIP")"
