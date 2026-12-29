# Secrets and credentials management

This policy covers secrets used by the TimeTug project, its GitHub Actions workflows and its app.

## Storage and access

- Repository and organization credentials are stored only in GitHub's encrypted Secrets, scoped to protected
  GitHub Environments:
  - `release` for stable release signing, notarization, OAuth client secrets and the Sparkle update key,
  - `beta` for beta build signing and the Sparkle update key,
  - `appstore` for App Store Connect signing and upload,
  - `hosting` for website deployment (uses keyless Workload Identity Federation, not a stored service-account
    key),
  - `bump` for the short-lived token minted by the `timetug-bot` GitHub App.
- Environment secrets require reviewer approval where configured. Workflows that run on pull requests (`ci.yml`,
  `security.yml`, `dco.yml`) have read-only permissions and cannot read repository or environment secrets.
- Signing keys and public keys are never committed to the repository. Local signing overrides and OAuth config
  files are stored in git-ignored files under `Apps/macOS/Config/` (see `.gitignore`).
- User calendar credentials and OAuth tokens in the app are stored in the macOS Keychain through
  `Packages/CalendarApple/Sources/CalendarApple/KeychainCredentialStore.swift`; logs and error reports must not
  include tokens, credentials, event titles or links.
- GitHub secret scanning and push protection are enabled on the public repository. The release workflow uses the
  short-lived `github.token`; no long-lived personal access token is stored for release automation.

## Rotation and removal

- Rotate a secret immediately if it is exposed, suspected compromised, or no longer needed. Remove it from the
  environment after rotation.
- Rotate OAuth client secrets and Apple/Developer ID signing material when membership changes, at least annually,
  or on vendor guidance. Update the corresponding GitHub Environment secret and re-run a verification workflow.
- Rotate the Sparkle update signing key only as a coordinated app release: a new key must ship `SUPublicEDKey` in
  the app before downloads signed with the new key are published.
- The `timetug-bot` GitHub App private key is used only inside the `bump` environment to mint short-lived tokens;
  rotate the key and uninstall unused installations promptly.
- Review environment access and environment protection rules with the repository access review in
  [GOVERNANCE.md](../GOVERNANCE.md).

## Handling incidents

If a secret is committed or published, remove it from the public location, revoke and rotate it first, then
review logs and release history for misuse. Report a project credential exposure through the private channel in
[SECURITY.md](../SECURITY.md).
