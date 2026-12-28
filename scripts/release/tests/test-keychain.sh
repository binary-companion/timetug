#!/usr/bin/env bash
# Tests scripts/release/keychain.sh with a fake security(1) tool.
set -euo pipefail
# shellcheck source=scripts/dev/test-lib.sh
source "$(dirname "$0")/../../dev/test-lib.sh"
export CALLS="$T/calls" PATH="$T/bin:$PATH"
mkdir -p "$T/bin"
cat > "$T/bin/security" <<'STUB'
#!/usr/bin/env bash
printf '%s\n' "$*" >> "$CALLS"
if [ "$#" -eq 3 ] && [ "$1 $2 $3" = "list-keychains -d user" ]; then
  printf '    "/Users/me/Library/Keychains/login.keychain-db"\n    "/Library/Keychains/System.keychain"\n'
fi
if [ "$1 $2" = "find-identity -v" ]; then
  printf '  1) ABC "Developer ID Application: Other Team (OTHER12345)"\n'
  printf '  2) DEF "Developer ID Application: Test Team (TEAM123456)"\n'
fi
if [ "$1" = delete-keychain ] && [ -n "${FAIL_DELETE:-}" ]; then exit 1; fi
exit 0
STUB
chmod +x "$T/bin/security"
# shellcheck source=scripts/release/keychain.sh
source "$ROOT/scripts/release/keychain.sh"

# keychain_list turns the quoted multiline output into one unquoted line.
list="$(keychain_list)"
case "$list" in *login.keychain-db*System.keychain*) ;; *) fail "keychain_list lost a keychain: $list";; esac
case "$list" in *'"'*|*$'\n'*) fail "keychain_list kept quotes or newlines: $list";; esac

# create, import, partition and select issue the expected security(1) calls.
: > "$CALLS"
keychain_create "$T/keychain-db" "keychain-pass"
keychain_import "$T/keychain-db" "$T/cert.p12" "p12-pass" /usr/bin/codesign /usr/bin/productbuild
keychain_partition "$T/keychain-db" "keychain-pass"
keychain_select "$T/keychain-db" "orig1 orig2"
for expected in \
  "create-keychain -p keychain-pass $T/keychain-db" \
  "set-keychain-settings -lut 21600 $T/keychain-db" \
  "unlock-keychain -p keychain-pass $T/keychain-db" \
  "import $T/cert.p12 -k $T/keychain-db -P p12-pass -T /usr/bin/codesign -T /usr/bin/productbuild" \
  "set-key-partition-list -S apple-tool:,apple:,codesign: -s -k keychain-pass $T/keychain-db" \
  "list-keychains -d user -s $T/keychain-db orig1 orig2"; do
  grep -qxF "$expected" "$CALLS" || fail "missing security call: $expected"
done

# Importing without a trusted tool is refused before security is called.
: > "$CALLS"
if keychain_import "$T/keychain-db" "$T/cert.p12" "p12-pass" 2>"$T/import.err"; then
  fail "keychain_import accepted no trusted tool"
fi
grep -q 'usage: keychain_import' "$T/import.err" || fail "keychain_import did not print usage"
[ ! -s "$CALLS" ] || fail "keychain_import called security without a trusted tool"

# The identity lookup selects the requested team.
identity="$(keychain_find_developer_id "$T/keychain-db" TEAM123456)"
[ "$identity" = "Developer ID Application: Test Team (TEAM123456)" ] || fail "identity lookup: $identity"

# restore puts the original list back and ignores a delete failure.
: > "$CALLS"
export FAIL_DELETE=1
keychain_restore "$T/keychain-db" "orig1 orig2" || fail "keychain_restore failed when delete failed"
unset FAIL_DELETE
grep -qxF "list-keychains -d user -s orig1 orig2" "$CALLS" || fail "keychain_restore did not restore the search list"
grep -qxF "delete-keychain $T/keychain-db" "$CALLS" || fail "keychain_restore did not delete the keychain"
echo PASS
