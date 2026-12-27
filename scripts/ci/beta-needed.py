#!/usr/bin/env python3
"""Print build or skip: does <head> change anything the app is built from since the last published beta?

The base is the newest beta-<build number> tag, not the previous commit, so an app change whose own beta run
was superseded or failed is still picked up by a later documentation push. Only paths known not to reach the
app count as "nothing": anything else, no beta tag yet, or an empty difference (a re-run) prints build.
"""
import re
import subprocess
import sys


def git(*args):
    return subprocess.run(['git', *args], stdout=subprocess.PIPE, check=True).stdout


# Nothing here is compiled or copied into the app. scripts/ is otherwise a build input (project.yml runs
# scripts/dev/link-signing.sh), and beta.yml decides how a beta is built.
NOT_IN_APP = re.compile(
    r'docs/|site/|artwork/|\.agents/'
    r'|[^/]*\.md$'
    r'|Apps/macOS/Tests/|Packages/[^/]+/Tests/'
    r'|scripts/[^/]+/tests/'
    r'|\.github/(?!workflows/beta\.yml$)')


def beta_needed(head):
    tags = sorted(tag for tag in git('tag', '--list', 'beta-*').decode().split() if re.fullmatch(r'beta-\d{14}', tag))
    if not tags:
        return True
    # No rename detection: a file moved out of the app shows as a deletion from it.
    changed = git('diff', '--name-only', '-z', '--no-renames', tags[-1], head, '--')
    paths = [path for path in changed.decode('utf-8', 'surrogateescape').split('\0') if path]
    return not paths or not all(NOT_IN_APP.match(path) for path in paths)


if __name__ == '__main__':
    print('build' if beta_needed(sys.argv[1]) else 'skip')
