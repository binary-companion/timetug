#!/usr/bin/env bash
# Sourceable helpers for the one library the Mac app pins (timetug-shared; since phase 6 the calendar connectors
# come inside it). Shared by scripts/ci/bump-pin.sh, scripts/ci/bump-major-guard.sh and
# scripts/dev/use-local-library.sh.

LIBRARY_PIN_PROJECT=Apps/macOS/project.yml
LIBRARY_PIN_SEMVER='^(0|[1-9][0-9]*)\.(0|[1-9][0-9]*)\.(0|[1-9][0-9]*)$'

# library_pin_key <library>: print the project.yml package key for a pinned library; return 1 when unknown.
library_pin_key() {
  case "$1" in
    timetug-shared) echo TimeTugShared ;;
    *) return 1 ;;
  esac
}

# library_pin_url <library>: print the repository URL the pin uses for that library.
library_pin_url() {
  printf 'https://github.com/binary-companion/%s\n' "$1"
}

is_retired_library() {
  [ "$1" = calendar-connectors ]
}

# print_retired_library_message [suffix]: explain on stderr why calendar-connectors is not bumped or overridden.
print_retired_library_message() {
  local suffix="${1:-}"
  {
    echo "calendar-connectors is no longer pinned by the Mac app (phase 6 of the Rust program): the connector"
    echo "library comes inside timetug-shared.${suffix}"
  } >&2
}

# require_library_version <version>: fail with status 2 and the standard message unless it is X.Y.Z.
require_library_version() {
  if ! [[ "$1" =~ $LIBRARY_PIN_SEMVER ]]; then
    echo "not X.Y.Z: $1" >&2
    return 2
  fi
}

# require_pin_project: fail with status 2 unless Apps/macOS/project.yml exists in the current directory.
require_pin_project() {
  [ -f "$LIBRARY_PIN_PROJECT" ] || { echo "$LIBRARY_PIN_PROJECT not found in $PWD" >&2; return 2; }
}

# read_pin <library>: print the exactVersion that follows the library's url inside its entry; empty if absent.
read_pin() {
  BUMP_KEY="$(library_pin_key "$1")" BUMP_URL="$(library_pin_url "$1")" perl -0ne 'print $1 if m{^[ \t]+\Q$ENV{BUMP_KEY}\E:[ \t]*\n[ \t]+url:[ \t]*\Q$ENV{BUMP_URL}\E[ \t]*\n[ \t]+exactVersion:[ \t]*([0-9.]+)[ \t]*$}m' "$LIBRARY_PIN_PROJECT"
}

# pinned_version <library>: print the current pin; fail with status 2 with the standard message when
# the pin is absent or not X.Y.Z.
pinned_version() {
  local current
  current="$(read_pin "$1")"
  if [ -z "$current" ]; then
    echo "$LIBRARY_PIN_PROJECT has no $(library_pin_key "$1") pin with url $(library_pin_url "$1") followed by exactVersion" >&2
    return 2
  fi
  if ! [[ "$current" =~ $LIBRARY_PIN_SEMVER ]]; then
    echo "current pin is not X.Y.Z: $current" >&2
    return 2
  fi
  printf '%s\n' "$current"
}
