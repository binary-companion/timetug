#!/usr/bin/env bash
# Download the pinned ShellCheck for the CI runner (Linux x86_64), verify the checksum, print the directory of the
# binary. The pin is scripts/dev/shellcheck-version.txt, which scripts/dev/lint.sh checks too.
set -euo pipefail
cd "$(dirname "$0")/../.."
dest="${1:?destination directory}"
# shellcheck source=scripts/dev/shellcheck-version.txt
source scripts/dev/shellcheck-version.txt
mkdir -p "$dest"
name="shellcheck-v$VERSION"
tarball="$dest/$name.tar.gz"
curl -sSL --fail --retry 3 -o "$tarball" \
  "https://github.com/koalaman/shellcheck/releases/download/v$VERSION/$name.linux.x86_64.tar.gz"
actual="$(shasum -a 256 "$tarball" | cut -d' ' -f1)"
[ "$actual" = "$SHA256" ] || { echo "error: ShellCheck checksum mismatch ($actual)" >&2; exit 1; }
tar -xzf "$tarball" -C "$dest" "$name/shellcheck"
echo "$dest/$name"
