#!/usr/bin/env bash
# Tests scripts/ci/google-oauth-config.sh, scripts/ci/microsoft-oauth-config.sh and the shared
# scripts/ci/oauth-xcconfig.sh helper with fake values only.
set -euo pipefail
# shellcheck source=scripts/dev/test-lib.sh
source "$(dirname "$0")/../../dev/test-lib.sh"
cd "$ROOT"
GOOGLE_HELPER="$ROOT/scripts/ci/google-oauth-config.sh"
MICROSOFT_HELPER="$ROOT/scripts/ci/microsoft-oauth-config.sh"
for helper in "$GOOGLE_HELPER" "$MICROSOFT_HELPER" "$ROOT/scripts/ci/oauth-xcconfig.sh"; do
  [ -f "$helper" ] || fail "helper $helper is missing"
done

# check_written <label> <helper> <function> <export-var> <file-prefix> <env...> -- <expected xcconfig lines...>
# Runs in a clean environment with a prior EXIT trap: the file must be 0600 under RUNNER_TEMP, exported to
# children, contain the expected lines, be removed on exit and leave the prior trap intact.
check_written() {
  local label="$1" helper="$2" function="$3" export_var="$4" prefix="$5"
  shift 5
  local envs=()
  while [ "$#" -gt 0 ] && [ "$1" != "--" ]; do envs+=("$1"); shift; done
  shift
  local dir="$T/written-$label"
  rm -rf "$dir"; mkdir -p "$dir"
  local out
  out="$(env -i PATH="$PATH" "${envs[@]}" RUNNER_TEMP="$dir" HELPER="$helper" MARK="$dir/prev-trap-ran" bash -c '
    set -euo pipefail
    trap "touch \"\$MARK\"" EXIT
    source "$HELPER"
    "$1" "$RUNNER_TEMP"
    f="${!2}"
    [ -n "$f" ] || exit 11
    printf "%s\n" "$f"
    stat -c "%a" "$f" 2>/dev/null || stat -f "%Lp" "$f"
    cat "$f"
    [ "$(printenv "$2")" = "$f" ] || exit 12
  ' _ "$function" "$export_var")" || fail "$label: helper failed"
  local f expected actual
  f="$(printf '%s\n' "$out" | sed -n 1p)"
  [ "$(printf '%s\n' "$out" | sed -n 2p)" = 600 ] || fail "$label: mode is not 600"
  expected="$(printf '%s\n' "$@")"
  actual="$(printf '%s\n' "$out" | sed -n '3,$p')"
  [ "$actual" = "$expected" ] || fail "$label: xcconfig content is '$actual'"
  case "$f" in "$dir/$prefix".*) ;; *) fail "$label: file is not $prefix.* under RUNNER_TEMP";; esac
  [ ! -e "$f" ] || fail "$label: temp file not removed on exit"
  [ -e "$dir/prev-trap-ran" ] || fail "$label: existing EXIT trap was clobbered"
}

# check_untouched <label> <helper> <function> <export-var> [env assignments...]
check_untouched() {
  local label="$1" helper="$2" function="$3" export_var="$4"
  shift 4
  local dir="$T/untouched-$label"
  rm -rf "$dir"; mkdir -p "$dir"
  env -i PATH="$PATH" "$@" RUNNER_TEMP="$dir" HELPER="$helper" bash -c '
    set -euo pipefail
    source "$HELPER"
    "$1" "$RUNNER_TEMP"
    [ -z "$(printenv "$2" || true)" ] || exit 21
  ' _ "$function" "$export_var" || fail "$label: helper failed or exported a path"
  [ -z "$(ls -A "$dir")" ] || fail "$label: a file was written"
}

# check_one_set <label> <GOOGLE_OAUTH assignment>: exactly one Google value fails clearly, prints no value, writes nothing.
check_one_set() {
  local label="$1" assignment="$2"
  local dir="$T/one-$label"
  rm -rf "$dir"; mkdir -p "$dir"
  local err
  if err="$(env -i PATH="$PATH" "$assignment" RUNNER_TEMP="$dir" HELPER="$GOOGLE_HELPER" bash -c '
      set -euo pipefail
      source "$HELPER"
      prepare_google_oauth_xcconfig "$RUNNER_TEMP"' 2>&1)"; then
    fail "$label: expected failure"
  fi
  case "$err" in *test-client-*) fail "$label: message leaked a value";; esac
  case "$err" in *GOOGLE_OAUTH_CLIENT_ID*GOOGLE_OAUTH_CLIENT_SECRET*|*both*) ;; *) fail "$label: unclear message: $err";; esac
  [ -z "$(ls -A "$dir")" ] || fail "$label: a file was written"
}

check_written google-both "$GOOGLE_HELPER" prepare_google_oauth_xcconfig TIMETUG_GOOGLE_XCCONFIG google-oauth \
  GOOGLE_OAUTH_CLIENT_ID=test-client-id GOOGLE_OAUTH_CLIENT_SECRET=test-client-secret -- \
  "GOOGLE_OAUTH_CLIENT_ID = test-client-id" "GOOGLE_OAUTH_CLIENT_SECRET = test-client-secret"
check_untouched google-unset "$GOOGLE_HELPER" prepare_google_oauth_xcconfig TIMETUG_GOOGLE_XCCONFIG
check_untouched google-empty "$GOOGLE_HELPER" prepare_google_oauth_xcconfig TIMETUG_GOOGLE_XCCONFIG \
  GOOGLE_OAUTH_CLIENT_ID= GOOGLE_OAUTH_CLIENT_SECRET=
check_one_set google-id-only GOOGLE_OAUTH_CLIENT_ID=test-client-id
check_one_set google-secret-only GOOGLE_OAUTH_CLIENT_SECRET=test-client-secret

check_written microsoft-set "$MICROSOFT_HELPER" prepare_microsoft_oauth_xcconfig TIMETUG_MICROSOFT_XCCONFIG microsoft-oauth \
  MICROSOFT_OAUTH_CLIENT_ID=test-client-id -- \
  "MICROSOFT_OAUTH_CLIENT_ID = test-client-id"
check_untouched microsoft-unset "$MICROSOFT_HELPER" prepare_microsoft_oauth_xcconfig TIMETUG_MICROSOFT_XCCONFIG
check_untouched microsoft-empty "$MICROSOFT_HELPER" prepare_microsoft_oauth_xcconfig TIMETUG_MICROSOFT_XCCONFIG \
  MICROSOFT_OAUTH_CLIENT_ID=

# Both helpers in one shell (the order build-release.sh uses): both files are removed on exit, the prior trap
# runs once, and re-sourcing the shared helper does not forget the first file.
dir="$T/both"; mkdir -p "$dir"
out="$(env -i PATH="$PATH" GOOGLE_OAUTH_CLIENT_ID=google-id GOOGLE_OAUTH_CLIENT_SECRET=google-secret \
  MICROSOFT_OAUTH_CLIENT_ID=ms-id RUNNER_TEMP="$dir" GOOGLE_HELPER="$GOOGLE_HELPER" \
  MICROSOFT_HELPER="$MICROSOFT_HELPER" MARK="$dir/prev-trap-ran" bash -c '
    set -euo pipefail
    trap "touch \"\$MARK\"" EXIT
    source "$GOOGLE_HELPER"
    prepare_google_oauth_xcconfig "$RUNNER_TEMP"
    source "$MICROSOFT_HELPER"
    prepare_microsoft_oauth_xcconfig "$RUNNER_TEMP"
    g="$TIMETUG_GOOGLE_XCCONFIG"; m="$TIMETUG_MICROSOFT_XCCONFIG"
    [ -n "$g" ] && [ -n "$m" ] && [ "$g" != "$m" ] || exit 31
    [ -f "$g" ] && [ -f "$m" ] || exit 32
    printf "%s\n%s\n" "$g" "$m"
  ')" || fail "both helpers: failed"
g="$(printf '%s\n' "$out" | sed -n 1p)"
m="$(printf '%s\n' "$out" | sed -n 2p)"
[ ! -e "$g" ] && [ ! -e "$m" ] || fail "both helpers: temp files not removed on exit"
[ -e "$dir/prev-trap-ran" ] || fail "both helpers: existing EXIT trap was clobbered"

echo PASS
