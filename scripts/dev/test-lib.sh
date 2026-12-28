#!/usr/bin/env bash
# Sourceable helpers for the shell test scripts under scripts/*/tests/.
#
# When sourced, it sets:
#   ROOT  the repository root
#   T     a new temporary directory, removed when the test exits
# and traps EXIT to remove T. It also defines:
#   fail <message>  print FAIL: <message> to stderr and exit 1
#
# Usage from scripts/<area>/tests/test-*.sh:
#   # shellcheck source=scripts/dev/test-lib.sh
#   source "$(dirname "$0")/../../dev/test-lib.sh"
#   cd "$ROOT"

# shellcheck disable=SC2034  # used by the tests that source this file
ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
T="$(mktemp -d)"
trap 'rm -rf "$T"' EXIT
fail() { echo "FAIL: $*" >&2; exit 1; }
