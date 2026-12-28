#!/usr/bin/env bash
# Sourceable helpers for the temporary signing keychains used by the release scripts. Secrets are never printed.
#
# Callers keep their own secret checks, file decoding and cleanup trap; these functions only wrap the
# security(1) keychain commands that were copied between sign-app.sh, sign-and-notarize.sh and
# appstore-signing.sh.

# keychain_list: print the user's keychain search list on one line.
keychain_list() {
  security list-keychains -d user | tr -d '"' | tr '\n' ' '
}

# keychain_create <keychain> <password>: create, lock after six hours and unlock a temporary keychain.
keychain_create() {
  local keychain="$1" password="$2"
  security create-keychain -p "$password" "$keychain"
  security set-keychain-settings -lut 21600 "$keychain"
  security unlock-keychain -p "$password" "$keychain"
}

# keychain_import <keychain> <p12> <p12-password> <trusted-tool>...: import a certificate into a keychain.
keychain_import() {
  local keychain="$1" p12="$2" p12_password="$3"
  shift 3
  [ "$#" -gt 0 ] || { echo "usage: keychain_import <keychain> <p12> <p12-password> <trusted-tool>..." >&2; return 2; }
  local tool="$1"
  shift
  local args=(-T "$tool")
  while [ "$#" -gt 0 ]; do
    args+=(-T "$1")
    shift
  done
  security import "$p12" -k "$keychain" -P "$p12_password" "${args[@]}" >/dev/null
}

# keychain_partition <keychain> <password>: let Apple and codesign tools use the imported keys without prompts.
keychain_partition() {
  local keychain="$1" password="$2"
  security set-key-partition-list -S apple-tool:,apple:,codesign: -s -k "$password" "$keychain" >/dev/null
}

# keychain_select <keychain> <original>: put the temporary keychain first in the search list, keeping original.
keychain_select() {
  local keychain="$1" original="$2"
  # shellcheck disable=SC2086
  security list-keychains -d user -s "$keychain" $original
}

# keychain_delete <keychain>: remove a keychain, ignoring an already missing one.
keychain_delete() {
  security delete-keychain "$1" >/dev/null 2>&1 || true
}

# keychain_restore <keychain> <original>: restore the original search list and delete the temporary keychain.
keychain_restore() {
  local keychain="$1" original="$2"
  # shellcheck disable=SC2086
  security list-keychains -d user -s $original >/dev/null 2>&1 || true
  keychain_delete "$keychain"
}

# keychain_find_developer_id <keychain> <team-id>: print the Developer ID Application identity for the team.
keychain_find_developer_id() {
  local keychain="$1" team_id="$2"
  security find-identity -v -p codesigning "$keychain" \
    | sed -n "s/.*\"\(Developer ID Application: .*(${team_id})\)\".*/\1/p" | head -n 1
}
