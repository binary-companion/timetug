#!/usr/bin/env bash
# Zip the app for Sparkle, EdDSA-sign it and print UPDATE_ZIP, UPDATE_SIGNATURE and UPDATE_LENGTH as GITHUB_ENV lines.
# Usage: scripts/release/sign-update.sh <app-path> <zip-path> >> "$GITHUB_ENV"
# Only those lines may reach stdout: GitHub fails the step on any line that is not NAME=value.
# Environment: SPARKLE_PRIVATE_KEY (required; never printed).
# The Sparkle tools and the key file live in a private temporary directory that is removed on exit.
set -euo pipefail
[ "$#" -eq 2 ] || { echo "usage: $0 <app-path> <zip-path>" >&2; exit 2; }
APP_PATH="$1"
ZIP="$2"
: "${SPARKLE_PRIVATE_KEY:?SPARKLE_PRIVATE_KEY is required}"
cd "$(dirname "$0")/../.."

scripts/release/make-update-zip.sh "$APP_PATH" "$ZIP" >&2

WORK="$(mktemp -d "${RUNNER_TEMP:-${TMPDIR:-/tmp}}/sparkle.XXXXXX")"
trap 'rm -rf "$WORK"' EXIT
BIN="$(scripts/release/fetch-sparkle-tools.sh "$WORK")"
umask 077
printf '%s' "$SPARKLE_PRIVATE_KEY" > "$WORK/sparkle.key"
SIG="$("$BIN/sign_update" --ed-key-file "$WORK/sparkle.key" "$ZIP")"
SIG_VALUE="$(sed -n 's/.*sparkle:edSignature="\([^"]*\)".*/\1/p' <<<"$SIG")"
[ -n "$SIG_VALUE" ] || { echo "::error::could not read edSignature from sign_update output" >&2; exit 1; }

echo "UPDATE_ZIP=$ZIP"
echo "UPDATE_SIGNATURE=$SIG_VALUE"
echo "UPDATE_LENGTH=$(wc -c < "$ZIP" | tr -d ' ')"
