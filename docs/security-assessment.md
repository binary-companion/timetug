# Security self-assessment

- Project: TimeTug (`binary-companion/timetug`)
- Assessor: Scott O'Bryan, Binary Companion LLC
- Date: 2026-12-29
- Scope: macOS app, local Swift packages, CI/release workflows and update distribution.
- Method: review of the architecture and data flows, repository settings, workflows, dependency pins, release
  process and the OpenSSF Baseline criteria; automated checks added in this review.

## Summary

TimeTug is a signed and notarized macOS app that reads calendar data locally, stores credentials in the
Keychain, and runs in a sandbox. The main security-sensitive areas are malicious event content, OAuth and
Keychain handling, Sparkle updates, and the release signing chain. The repository now has documented threat
modeling, dependency management, secret management and vulnerability-management policies, DCO enforcement,
SCA/SAST workflow gates, signed release hash manifests and SBOMs for compiled assets.

## Findings and actions

| Area | Finding | Status |
|---|---|---|
| Release signing | Release DMGs were notarized and Sparkle updates signed, but no signed hash manifest or SBOM was attached. | **Addressed:** release workflow generates a CycloneDX SBOM, `SHA256SUMS`, and a Sigstore bundle; verification is documented in `docs/release-verification.md`. |
| Dependency locking | Local Swift package lockfiles were ignored; package versions were pinned only in `project.yml`. | **Addressed:** committed `Package.resolved` files and documented the pinning scheme in `docs/dependency-management.md`. |
| Dependency vulnerabilities | No automated SCA gate in this repository. | **Addressed:** OSV-Scanner job in `.github/workflows/security.yml`; policy in `docs/vulnerability-management.md`. |
| Static analysis | No dedicated SAST workflow or thresholds. | **Addressed:** Semgrep Swift/secrets job in `.github/workflows/security.yml`; thresholds in `docs/vulnerability-management.md`. |
| Contribution authorization | Commits did not require a DCO assertion. | **Addressed:** DCO requirement in `CONTRIBUTING.md` and `.github/workflows/dco.yml`. |
| Secrets policy | Secrets were limited to protected environments, but not documented. | **Addressed:** `docs/secrets-management.md` records storage, access and rotation. |
| Vulnerability disclosure | SECURITY.md covers private reporting; public advisory record was missing. | **Addressed:** `docs/security-advisories.md` records the public list (currently no advisories) and process. |
| Support and governance | No explicit support duration or collaborator access policy. | **Addressed:** `SUPPORT.md` and `GOVERNANCE.md`. |
| Review requirement | Branch ruleset requires a pull request but allows merge with zero approving reviews; the project has one maintainer. | **Open:** configure and sustain non-author review when a second trusted maintainer is added; using an admin bypass would not satisfy the control. |
| License | Source is MIT plus Commons Clause, which is not OSI/FSF approved. | **Accepted risk:** the owner is not changing the license at this time. |
| Public vulnerability data | No vulnerabilities have been publicly disclosed as of this date. | **Monitored:** advisories will be published under `docs/security-advisories.md`. |
| Threat model | Threat analysis existed in design notes but was not consolidated. | **Addressed:** `docs/threat-model.md`. |

## Positive controls observed

- Organization MFA, read-only default repository permission and active branch/tag rulesets.
- App sandbox, Keychain storage, hardened runtime, Developer ID signing and notarization for stable builds.
- Pull-request workflows use read-only permissions and no secrets; signing secrets live in protected
  environments and are not available to pull requests.
- Pinned actions with commit SHAs, workflow contract tests, ShellCheck and pinned test tooling.
- Dependabot and dedicated bump workflows for shared libraries; architecture and pin consistency checks.
- Existing security reporting policy and private GitHub Security Advisories channel.

## Next review

Review after the next major release, after any change to signing keys or release workflows, or within 12
months, whichever comes first.
