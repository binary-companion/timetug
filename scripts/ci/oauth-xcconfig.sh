#!/usr/bin/env bash
# Sourceable helper: write OAuth client settings to a mode-600 xcconfig file outside the repo and remove it on exit.
# Callers (google-oauth-config.sh, microsoft-oauth-config.sh) own their environment checks and messages.

if [ -z "${_TT_OAUTH_LOADED:-}" ]; then
  _TT_OAUTH_LOADED=1
  _TT_OAUTH_TEMPS=""
  _TT_OAUTH_TRAP_CHAINED=0
fi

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
  local umask_old
  umask_old="$(umask)"
  umask 077
  local file
  file="$(mktemp "$dir/$prefix.XXXXXX")" || { umask "$umask_old"; return 1; }
  umask "$umask_old"
  chmod 600 "$file"
  printf '%s\n' "$@" > "$file"
  _TT_OAUTH_TEMPS="${_TT_OAUTH_TEMPS:+$_TT_OAUTH_TEMPS$'\n'}$file"
  if [ "$_TT_OAUTH_TRAP_CHAINED" != 1 ]; then
    local prev=""
    eval "set -- $(trap -p EXIT)"
    [ "${1:-}" = "trap" ] && prev="${3:-}"
    # shellcheck disable=SC2064
    trap "${prev:+$prev; }_tt_oauth_cleanup" EXIT
    _TT_OAUTH_TRAP_CHAINED=1
  fi
  export "$export_var=$file"
}
