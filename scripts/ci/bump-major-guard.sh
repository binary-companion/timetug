#!/usr/bin/env bash
# Decides whether a library release may be bumped in the Mac app.
#
#   scripts/ci/bump-major-guard.sh timetug-shared <X.Y.Z>     (run from the repository root)
#
# Prints `skip` when the new major version is greater than the major version pinned in Apps/macOS/project.yml
# (2 since phase 6 of the Rust program; a new major such as 3.0.0 needs a deliberate move), otherwise `proceed`. Exits 2 with a
# message on stderr for a bad library or version. The argument rules and the pin lookup are the ones in
# bump-pin.sh (same key mapping, same X.Y.Z expression, same exactVersion-after-url match).
set -euo pipefail
# shellcheck source=scripts/ci/library-pin.sh
source "$(dirname "$0")/library-pin.sh"

usage() {
  echo "usage: bump-major-guard.sh timetug-shared X.Y.Z" >&2
  exit 2
}

[ "$#" -eq 2 ] || usage
library="$1"
version="$2"

if is_retired_library "$library"; then
  print_retired_library_message
  exit 2
fi
KEY="$(library_pin_key "$library")" || { echo "unknown library: $library" >&2; usage; }

URL="$(library_pin_url "$library")"
PROJECT="$LIBRARY_PIN_PROJECT"

require_library_version "$version" || exit 2
require_pin_project || exit 2

export BUMP_KEY="$KEY" BUMP_URL="$URL"
current="$(pinned_version "$PROJECT" "$KEY" "$URL")" || exit 2

cur_major="${current%%.*}"
new_major="${version%%.*}"
if (( new_major > cur_major )); then echo skip; else echo proceed; fi
