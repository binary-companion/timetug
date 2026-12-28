"""Checks security and coverage invariants that shell syntax validation cannot see."""
from pathlib import Path
import os
import re
import sys
import yaml

# WORKFLOW_CONTRACTS_ROOT points at another tree (test-workflows.sh uses it to prove that mutated copies fail).
root = Path(os.environ.get('WORKFLOW_CONTRACTS_ROOT') or Path(__file__).resolve().parents[3])
workflows = {}
errors = []
for path in sorted((root / '.github/workflows').glob('*.yml')):
    document = yaml.safe_load(path.read_text())
    workflows[path.name] = document
    for name, job in document['jobs'].items():
        for step in job.get('steps', []):
            action = step.get('uses')
            if action and not re.fullmatch(r'[^@]+@[0-9a-f]{40}', action):
                errors.append(f'{path.name}/{name}: action is not pinned: {action}')

pr = workflows['firebase-hosting-pull-request.yml']
for name in ('ci.yml', 'firebase-hosting-pull-request.yml'):
    pr_text = (root / '.github/workflows' / name).read_text()
    # No secret reaches a PR-triggered workflow. (The Docker Hub pull token was the one exception while ci.yml ran
    # the Linux job; that job moved to timetug-shared, so the exception is gone.)
    allowed_secrets = set()
    used_secrets = set(re.findall(r'secrets\.([A-Za-z0-9_]+)', pr_text))
    if 'pull_request_target' in pr_text or used_secrets - allowed_secrets or 'firebaseServiceAccount' in pr_text:
        errors.append(f'{name}: PR-triggered workflow must not use pull_request_target or secrets')
if pr.get('permissions') != {'contents': 'read'}:
    errors.append('PR website workflow must have read-only contents permission')
if not any('verify.sh release-tools' in step.get('run', '') for job in pr['jobs'].values() for step in job['steps']):
    errors.append('PR website workflow does not validate the website')
pr_runs = '\n'.join(step.get('run', '') for job in pr['jobs'].values() for step in job['steps'])
if 'requirements-test.txt' not in pr_runs:
    errors.append('PR website workflow does not install pinned test prerequisites')
if 'build/verify-venv/bin:$PATH' not in pr_runs:
    errors.append('PR website workflow does not use pinned test prerequisites')

ci = workflows['ci.yml']
# Core's Linux portability job moved to binary-companion/timetug-shared with the package; a required check named
# core-linux would never report here again, so the job must not return without its package.
if 'core-linux' in ci['jobs']:
    errors.append('CI must not have a core-linux job: TimeTugCore is tested on Linux in timetug-shared')
# A workflow must not name a package directory that does not exist (the moved packages are gone from Packages/).
for name, document in workflows.items():
    for package in sorted(set(re.findall(r'\bPackages/([A-Za-z0-9_]+)', (root / '.github/workflows' / name).read_text()))):
        if not (root / 'Packages' / package).is_dir():
            errors.append(f'{name}: names Packages/{package}, which does not exist')
tooling = ci['jobs'].get('release-tooling')
if tooling is None:
    errors.append('CI missing release-tooling job')
else:
    runs = '\n'.join(step.get('run', '') for step in tooling['steps'])
    if 'scripts/dev/verify.sh release-tools' not in runs:
        errors.append('CI release-tooling job does not use verify.sh release-tools')
    if 'requirements-test.txt' not in runs:
        errors.append('CI release-tooling job does not install pinned prerequisites')
    if 'build/verify-venv/bin:$PATH' not in runs:
        errors.append('CI release-tooling job does not use pinned prerequisites')

# Secrets are only readable through a protected environment (spec section 8). There is no exception: the Docker Hub
# pull token moved with the Linux job to timetug-shared.
ALLOWED_OUTSIDE_ENVIRONMENT = {}
IGNORED_SECRETS = {'GITHUB_TOKEN'}
EXPECTED_ENVIRONMENTS = {
    'beta.yml': 'beta',
    'release.yml': 'release',
    'appstore.yml': 'appstore',
    'firebase-hosting-merge.yml': 'hosting',
    'bump-dependencies.yml': 'bump',
}
for file_name, document in workflows.items():
    allowed = ALLOWED_OUTSIDE_ENVIRONMENT.get(file_name, set())
    for job_name, job in document['jobs'].items():
        used = set(re.findall(r'secrets\.([A-Za-z0-9_]+)', yaml.safe_dump(job))) - IGNORED_SECRETS - allowed
        environment = job.get('environment')
        if used and not environment:
            errors.append(f'{file_name}/{job_name}: reads secrets.{sorted(used)[0]} but declares no environment')
        expected = EXPECTED_ENVIRONMENTS.get(file_name)
        if used and environment and expected and environment != expected:
            errors.append(f'{file_name}/{job_name}: environment is {environment!r}, expected {expected!r}')

# The website deploys with GitHub's OIDC identity through Workload Identity Federation, never a stored Firebase key.
# The federation provider accepts only tokens whose environment claim is `hosting` (phase 1.5 plan, Task 2).
hosting_path = root / '.github/workflows/firebase-hosting-merge.yml'
hosting_text = hosting_path.read_text()
hosting = workflows['firebase-hosting-merge.yml']
hosting_permissions = hosting.get('permissions') or {}
if hosting_permissions.get('id-token') != 'write' or hosting_permissions.get('contents') != 'read':
    errors.append('firebase-hosting-merge.yml must set permissions contents: read and id-token: write')
if 'secrets.' in hosting_text.replace('secrets.GITHUB_TOKEN', '') or 'firebaseServiceAccount' in hosting_text:
    errors.append('firebase-hosting-merge.yml must not read secrets or a Firebase service account key')
for job_name, job in hosting['jobs'].items():
    if job.get('environment') != 'hosting':
        errors.append(f'firebase-hosting-merge.yml/{job_name}: must declare environment: hosting')
    auth = [step for step in job['steps'] if str(step.get('uses', '')).startswith('google-github-actions/auth@')]
    if not auth or not {'workload_identity_provider', 'service_account'} <= set(auth[0].get('with', {})):
        errors.append(f'firebase-hosting-merge.yml/{job_name}: must sign in with google-github-actions/auth and Workload Identity Federation')

# The dependency bump workflow opens (and supersedes) pull requests but never merges one. Its app token carries
# only the two permissions it needs, whatever the installation itself holds. Only timetug-shared is bumped (the
# connectors came inside it in phase 6): a manual dispatch offers exactly that; a dispatch event may still carry
# calendar-connectors (the connectors' notify job), which the guard step ends with a notice. The job `if` allows
# exactly those two names, and the concurrency group and step environment use the same expression. Step
# behaviour is tested in test-bump-workflow-step.sh; this is the only owner of the workflow's structure rules.
bump = workflows['bump-dependencies.yml']
bump_text = (root / '.github/workflows/bump-dependencies.yml').read_text()


def bump_check(condition, message):
    if not condition:
        errors.append(f'bump-dependencies.yml: {message}')


BUMP_LIBRARIES = ['timetug-shared']
PAYLOAD_LIBRARY = 'github.event.client_payload.library'
TOKEN_ACTION = 'actions/create-github-app-token@acaece7d8da19e4b5d04e168913c70a76932682e'
CHECKOUT_ACTION = 'actions/checkout@3d3c42e5aac5ba805825da76410c181273ba90b1'

triggers = bump.get('on', bump.get(True))
bump_check(isinstance(triggers, dict) and set(triggers) == {'repository_dispatch', 'workflow_dispatch'},
           'the triggers must be exactly repository_dispatch and workflow_dispatch (never pull_request_target or push)')
triggers = triggers if isinstance(triggers, dict) else {}
bump_check((triggers.get('repository_dispatch') or {}).get('types') == ['library-released'],
           'repository_dispatch types must be exactly [library-released]')
inputs = (triggers.get('workflow_dispatch') or {}).get('inputs') or {}
bump_check(set(inputs) == {'library', 'version'},
           f'workflow_dispatch inputs must be exactly library and version, got {sorted(inputs)}')
bump_check(inputs.get('library', {}).get('type') == 'choice'
           and inputs.get('library', {}).get('options') == BUMP_LIBRARIES
           and inputs.get('library', {}).get('required') is True,
           f'the library input must be a required choice of exactly {BUMP_LIBRARIES}')
bump_check(inputs.get('version', {}).get('required') is True, 'the version input must be required')
bump_check(bump.get('permissions') == {}, 'the workflow-level permissions must be {}')
bump_check(bump.get('concurrency') == {'group': 'bump-${{ %s || inputs.library }}' % PAYLOAD_LIBRARY,
                                       'cancel-in-progress': False},
           'concurrency must be one group per library (bump-<library>) without cancelling')
jobs = bump.get('jobs') or {}
bump_check(list(jobs) == ['bump'], 'the workflow must have exactly the job bump')
job = jobs.get('bump') or {}
condition = job.get('if')
bump_check(condition == "github.event_name == 'workflow_dispatch' || "
                       "contains(fromJSON('[\"calendar-connectors\",\"timetug-shared\"]'), "
                       "github.event.client_payload.library)",
           'the job must run only for a manual dispatch or for a payload library in the two-name allow-list')
bump_check(job.get('environment') == 'bump', 'the job must use the bump environment (it holds the bot key)')
bump_check(job.get('runs-on') == 'ubuntu-latest', 'the job must run on ubuntu-latest')
bump_check(job.get('permissions') == {'contents': 'read'}, 'the job permissions must be exactly contents: read')
bump_check(job.get('env') == {'LIBRARY': '${{ %s || inputs.library }}' % PAYLOAD_LIBRARY,
                              'VERSION': '${{ github.event.client_payload.version || inputs.version }}'},
           'the job env must be exactly LIBRARY and VERSION, each from the payload or the input')
bump_check('continue-on-error' not in job, 'the job must not set continue-on-error')
steps = job.get('steps') or []
bump_check(len(steps) == 5, 'the job must have exactly five steps: token, checkout, guard, move, open')
if len(steps) == 5:
    token, checkout, guard, move, open_pr = steps
    bump_check(token.get('id') == 'app' and token.get('uses') == TOKEN_ACTION,
               'the first step must be the token step (id app) pinned to the reviewed create-github-app-token SHA')
    bump_check(token.get('with') == {'app-id': '${{ vars.BUMP_APP_ID }}',
                                     'private-key': '${{ secrets.BUMP_APP_PRIVATE_KEY }}',
                                     'owner': '${{ github.repository_owner }}',
                                     'repositories': 'timetug',
                                     'permission-contents': 'write',
                                     'permission-pull-requests': 'write'},
               'the token step must be scoped to repositories: timetug with exactly permission-contents: write and '
               'permission-pull-requests: write')
    bump_check(checkout.get('uses') == CHECKOUT_ACTION,
               'the checkout must be pinned to the reviewed actions/checkout SHA')
    bump_check(checkout.get('with') == {'ref': 'master', 'token': '${{ steps.app.outputs.token }}'},
               'the checkout must be ref: master with the app token (so the push is made by the bot)')
    guard_run = guard.get('run', '')
    bump_check(guard.get('name') == 'Skip new major versions' and guard.get('id') == 'guard'
               and 'env' not in guard and '${{' not in guard_run
               and 'scripts/ci/bump-major-guard.sh "$LIBRARY" "$VERSION"' in guard_run
               and 'calendar-connectors)' in guard_run
               and '::notice::' in guard_run and 'decision=' in guard_run
               and 'exit 0' in guard_run and 'continue-on-error' not in guard,
               'the third step must be the guard (id guard): it ends a calendar-connectors dispatch with a notice and '
               'exit 0, calls bump-major-guard.sh with LIBRARY and VERSION and writes its decision to the step output')
    move_run = move.get('run', '')
    bump_check('timetug-shared) ;;' in move_run and 'calendar-connectors' not in move_run and '${{' not in move_run,
               'the Move the pin step must check LIBRARY against the timetug-shared allow-list itself and receive its '
               'values through env')
    for gated in (move, open_pr):
        bump_check(gated.get('if') == "steps.guard.outputs.decision == 'proceed'",
                   f"the step {gated.get('name')!r} must run only when the guard decided proceed")
    bump_check(move.get('name') == 'Move the pin' and open_pr.get('name') == 'Open the pull request',
               'the last two steps must be "Move the pin" and "Open the pull request", in that order')
    for step in (move, open_pr):
        run = step.get('run', '')
        bump_check(step.get('env') == {'GH_TOKEN': '${{ steps.app.outputs.token }}'},
                   f"the step {step.get('name')!r} env must be exactly GH_TOKEN (the app token)")
        bump_check('${{' not in run,
                   f"the step {step.get('name')!r} must not contain GitHub expressions (values reach it through env)")
        bump_check('continue-on-error' not in step, f"the step {step.get('name')!r} must not set continue-on-error")
        bump_check(not re.search(r'gh\s+pr\s+merge|--auto\b|--admin\b|--label|--add-label|/merge\b|gh\s+workflow\s+run', run),
                   f"the step {step.get('name')!r} must never merge, auto-merge, label or start workflows")
bump_runs = '\n'.join(step.get('run', '') for step in steps)
bump_check(not re.search(r'gh\s+pr\s+merge|--auto\b|\bmerge\b', bump_runs),
           'must never merge a pull request (no gh pr merge, --auto or merge)')
bump_check('resolved-version' not in bump_text and 'RECORDED' not in bump_text and 'Package.resolved' not in bump_text,
           'the connector-pin logic (resolved-version.py, Package.resolved, RECORDED) must be gone')
for line in bump_text.splitlines():
    uses = re.match(r'\s*(?:-\s*)?uses:\s*(\S+)(.*)', line)
    if uses:
        bump_check(re.fullmatch(r'[\w./-]+@[0-9a-f]{40}', uses.group(1)) and re.match(r'\s*# v\d+\s*$', uses.group(2)),
                   f'every action must be pinned by commit SHA with the tag in a comment: {line.strip()}')
bump_check('refs/pull' not in bump_text and 'pull_request' not in bump_text,
           'the workflow must not mention pull_request triggers')

# The OAuth client secrets belong to the privileged build workflows only, never to PR CI.
for name in ('beta.yml', 'release.yml'):
    text = (root / '.github/workflows' / name).read_text()
    for secret in ('GOOGLE_OAUTH_CLIENT_ID', 'GOOGLE_OAUTH_CLIENT_SECRET', 'MICROSOFT_OAUTH_CLIENT_ID'):
        if f'secrets.{secret}' not in text:
            errors.append(f'{name}: must reference secrets.{secret}')
if re.search(r'GOOGLE_OAUTH|MICROSOFT_OAUTH', (root / '.github/workflows/ci.yml').read_text()):
    errors.append('ci.yml: must not reference the OAuth secrets')

# beta.yml runs beta-needed.py and passes its answer to the signing gate.
beta_text = (root / '.github/workflows/beta.yml').read_text()
for needle, message in (
    ('python3 scripts/ci/beta-needed.py "$HEAD_SHA"', 'beta.yml must run beta-needed.py with HEAD_SHA'),
    ('APP_CHANGED: ${{ steps.changes.outputs.build }}', 'beta.yml must pass the app-change answer to the signing gate'),
    ('[ "$APP_CHANGED" != true ]', 'beta.yml must stop signing when the app did not change'),
):
    if needle not in beta_text:
        errors.append(message)


if errors:
    for error in errors:
        print(f'FAIL: {error}', file=sys.stderr)
    sys.exit(1)
print('PASS: workflow contracts')
