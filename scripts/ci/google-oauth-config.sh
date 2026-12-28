#!/usr/bin/env bash
# Sourceable helper: hand the Google Desktop OAuth client to the build without writing it into the repo.
#
# prepare_google_oauth_xcconfig [DIR]
#   When GOOGLE_OAUTH_CLIENT_ID and GOOGLE_OAUTH_CLIENT_SECRET are both non-empty, writes them as xcconfig
#   lines to a mode-600 temp file under DIR (default: ${RUNNER_TEMP:-$TMPDIR}), exports TIMETUG_GOOGLE_XCCONFIG
#   pointing at it (scripts/dev/link-signing.sh links it in during `xcodegen generate`) and removes the file on
#   exit, keeping any EXIT trap that already exists. When neither is set it does nothing (local and PR builds stay
#   Google-less). When only one is set it fails; values are never printed.
# The client secret of a Desktop-app OAuth client is not confidential to Google, but it stays out of git.
# The file and EXIT-trap handling lives in scripts/ci/oauth-xcconfig.sh.

# shellcheck source=scripts/ci/oauth-xcconfig.sh
source "$(dirname "${BASH_SOURCE[0]}")/oauth-xcconfig.sh"

prepare_google_oauth_xcconfig() {
  local dir="${1:-${RUNNER_TEMP:-${TMPDIR:-/tmp}}}"
  local id="${GOOGLE_OAUTH_CLIENT_ID:-}" secret="${GOOGLE_OAUTH_CLIENT_SECRET:-}"
  if [ -z "$id" ] && [ -z "$secret" ]; then
    return 0
  fi
  if [ -z "$id" ] || [ -z "$secret" ]; then
    echo "error: set both GOOGLE_OAUTH_CLIENT_ID and GOOGLE_OAUTH_CLIENT_SECRET, or neither" >&2
    return 1
  fi
  _tt_oauth_xcconfig "$dir" google-oauth TIMETUG_GOOGLE_XCCONFIG \
    "GOOGLE_OAUTH_CLIENT_ID = $id" "GOOGLE_OAUTH_CLIENT_SECRET = $secret"
}
