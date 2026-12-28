#!/usr/bin/env bash
# Sourceable helper for scripts/release/make-dmg.sh and verify-dmg.sh: keep the throwaway dmgbuild
# virtualenv under build/dmg-venv in step with scripts/release/dmg/requirements.txt.

# ensure_dmg_venv <venv-path> <requirements-file>: create (or re-create when the pin changed or the install is
# incomplete) the virtualenv. Requires python3 on PATH; nothing is installed globally.
ensure_dmg_venv() {
  local venv="$1" requirements="$2"
  if [ ! -x "$venv/bin/dmgbuild" ] || ! "$venv/bin/python" -c 'import ds_store' 2>/dev/null \
    || ! cmp -s "$requirements" "$venv/requirements.installed"; then
    rm -rf "$venv"
    python3 -m venv "$venv" || return 1
    "$venv/bin/pip" install --quiet --disable-pip-version-check -r "$requirements" || {
      # When python3 is too old for the pin, pip only says that no such version exists.
      echo "error: could not install $requirements with $(command -v python3) ($("$venv/bin/python" --version));" \
        "that file names the Python it needs" >&2
      return 1
    }
    cp "$requirements" "$venv/requirements.installed"
  fi
}
