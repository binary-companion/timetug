#!/usr/bin/env bash
# Sourceable helper: hand the Microsoft Entra client id to the build without writing it into the repo.
#
# prepare_microsoft_oauth_xcconfig [DIR]
#   When MICROSOFT_OAUTH_CLIENT_ID is non-empty, writes it as an xcconfig line to a mode-600 temp file under DIR
#   (default: ${RUNNER_TEMP:-$TMPDIR}), exports TIMETUG_MICROSOFT_XCCONFIG pointing at it
#   (scripts/dev/link-signing.sh links it in during `xcodegen generate`) and removes the file on exit, keeping any
#   EXIT trap that already exists. When it is unset or empty it does nothing (local and PR builds stay Microsoft-less).
# A public client id is not confidential (it ships inside the app and appears in the sign-in URL), but it stays out of
# git and logs. The file and EXIT-trap handling lives in scripts/ci/oauth-xcconfig.sh.

# shellcheck source=scripts/ci/oauth-xcconfig.sh
source "$(dirname "${BASH_SOURCE[0]}")/oauth-xcconfig.sh"

prepare_microsoft_oauth_xcconfig() {
  local dir="${1:-${RUNNER_TEMP:-${TMPDIR:-/tmp}}}"
  local id="${MICROSOFT_OAUTH_CLIENT_ID:-}"
  [ -n "$id" ] || return 0
  _tt_oauth_xcconfig "$dir" microsoft-oauth TIMETUG_MICROSOFT_XCCONFIG \
    "MICROSOFT_OAUTH_CLIENT_ID = $id"
}
