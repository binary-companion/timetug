# Threat model

Scope: the TimeTug macOS app, its local Swift packages, release automation and update feed in
`binary-companion/timetug`. The Rust engine and calendar connectors are maintained in sibling repositories and
are treated as dependencies of this threat model.

## Assets

- Calendar events, attendee details, notes, meeting links and account identifiers read from EventKit and
  connector sources.
- OAuth tokens and calendar credentials stored in the macOS Keychain (`CalendarApple`).
- Users' attention and screen control during a tug window.
- Update feed integrity, app signing keys, notarization credentials, release artifacts and CI secrets.
- Source code integrity and the release tag history.

## Actors and trust boundaries

- **Local user** - trusted to configure the app and approve permissions.
- **Local attacker or malware** - untrusted; may try to read app data, modify local files or inject input.
- **Remote calendar and conference services** - untrusted input sources; event text and links can be
  malicious.
- **Network attacker** - untrusted; may intercept or modify traffic if TLS or update signatures are missing.
- **Contributor or account compromise** - untrusted code changes or stolen credentials could try to reach the
  primary branch, CI secrets or releases.
- **Third-party dependencies and Apple frameworks** - trusted only within pinned versions and platform
  protections.

Trust boundaries: EventKit and external calendar services to the app; the app to the Keychain and App Group;
the app to the network and OAuth loopback listener; pull requests to CI; merged code to protected release
environments; releases to users through the HTTPS update feed and GitHub.

## Threats and mitigations

| Threat | Mitigation |
|---|---|
| Malicious event text or meeting link executes or steals data | TimeTug only opens links after a user click and uses an allowlist for conference links (`docs/decisions/0004-conference-link-allowlist.md`). Event text stays data, not instructions. External AI features are off by default and require explicit consent; only limited fields are sent as documented in the privacy policy. |
| Local attacker reads calendar data, tokens or logs | App sandbox, App Group containers and Keychain-backed credential storage. The app's architecture tests check that logs do not record titles, links, tokens or passwords. |
| Update feed or release asset tampering | Releases are delivered over HTTPS. Stable DMG is signed with Developer ID and notarized; Sparkle zip is EdDSA-signed and verified against `SUPublicEDKey`. A SHA-256 manifest is signed with Sigstore cosign from the release workflow, and an SBOM is included. |
| Signing key or secret theft | Secrets exist only in protected GitHub Environments (`release`, `beta`, `appstore`, `hosting`, `bump`). Pull-request workflows cannot read secrets and use read-only permissions. Signing uses OIDC where possible; release tags are protected. |
| Malicious dependency or compromised upstream release | Exact version pins in `project.yml` and committed `Package.resolved` lockfiles, Dependabot and bump PRs, OSV-Scanner SCA gate, Semgrep SAST gate, licence checks and CycloneDX SBOMs. |
| Malicious contribution or account takeover | Pull requests, required CI checks, code owner review and DCO sign-off; the maintainer reviews all access changes (see `GOVERNANCE.md`). |
| OAuth redirect or loopback listener abuse | Loopback listener is local, uses PKCE/state validation and short-lived sessions; credentials are stored in the Keychain. |
| Oversized or hostile calendar payload causes denial of service | Platform/parser limits and timeouts in the engine and transport libraries; the app avoids logging untrusted payloads. |
| Compromised CI workflow changes release behavior | Workflows are pinned to commit SHAs, have least-privilege permissions, are checked by workflow contract tests, and release only from commits on `master` with environment approval. |

## Residual risks and assumptions

- TimeTug depends on Apple platform security, EventKit and the security of the user's macOS account. A fully
  compromised local machine can access unlocked app data.
- The project has a single maintainer. Non-author review depends on adding another trusted reviewer; account
  recovery and MFA are part of the organization controls.
- Sibling Rust libraries and their release artifacts are trusted after their own review and CI; TimeTug pins
  them and can block on their vulnerability reports.
- The app's source uses a source-available licence with a Commons Clause restriction; that is a licensing risk
  for downstream users, not a security control.

This threat model is reviewed at least every 12 months or after a significant architecture, dependency or
release-process change.
