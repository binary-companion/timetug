#!/usr/bin/env bash
# Sourceable helper: write OAuth client settings to a mode-600 xcconfig file outside the repo and remove it on exit.
# Callers (google-oauth-config.sh, microsoft-oauth-config.sh) own their environment checks and messages.

# The files to remove, one per line. Kept when a second caller sources this file again.
_TT_OAUTH_TEMPS="${_TT_OAUTH_TEMPS:-}"

_tt_oauth_cleanup() {
  local file
  while IFS= read -r file; do
    [ -z "$file" ] || rm -f "$file"
  done <<< "$_TT_OAUTH_TEMPS"
}

# _tt_oauth_xcconfig <dir> <file-prefix> <export-var> <line>...
#   Writes "<KEY> = <value>" lines to a mode-600 temp file named <file-prefix>.XXXXXX under dir, exports
#   <export-var> with its path, and removes it on exit. Every call adds its file to one cleanup list; an existing
#   EXIT trap is chained once and kept.
_tt_oauth_xcconfig() {
  local dir="$1" prefix="$2" export_var="$3"
  shift 3
  mkdir -p "$dir"
  local file
  file="$(mktemp "$dir/$prefix.XXXXXX")" || return 1 # mktemp creates it with mode 600
  printf '%s\n' "$@" > "$file"
  if [ -z "$_TT_OAUTH_TEMPS" ]; then
    local prev=""
    eval "set -- $(trap -p EXIT)"
    [ "${1:-}" = "trap" ] && prev="${3:-}"
    # shellcheck disable=SC2064
    trap "${prev:+$prev; }_tt_oauth_cleanup" EXIT
  fi
  _TT_OAUTH_TEMPS="${_TT_OAUTH_TEMPS:+$_TT_OAUTH_TEMPS$'\n'}$file"
  export "$export_var=$file"
}
