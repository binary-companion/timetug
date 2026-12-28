#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")/../.."
# shellcheck source=scripts/dev/shellcheck-version.txt
source scripts/dev/shellcheck-version.txt
found="$(shellcheck --version 2>/dev/null | sed -n 's/^version: //p')" || found=none
[ "$found" = "$VERSION" ] || { echo "ShellCheck $VERSION is required; found $found" >&2; exit 2; }
# Every shell script under scripts/, at full severity, following sourced helpers. Two style notes are excluded:
#   SC2015  `test && pass || fail` is used on purpose where the middle command cannot fail.
#   SC2016  `$` in single quotes is meant literally (perl programs, GitHub expressions, build settings).
find scripts -type f -name '*.sh' -print0 | xargs -0 shellcheck -s bash -x -e SC2015,SC2016
