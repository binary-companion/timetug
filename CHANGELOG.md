## Changelog

All notable changes to TimeTug are recorded here. Release notes on the
[Releases page](https://github.com/binary-companion/timetug/releases) are the canonical per-release record.

### Unreleased

- Add OSPS Baseline policy documents, DCO enforcement, dependency and static-analysis security checks, signed
  release hash manifests and CycloneDX SBOMs for compiled release assets.
- Commit SwiftPM `Package.resolved` lockfiles for the local packages.

### 3.1.0 - 2026-11-25

- Track work in GitHub issues with real-time status tracking and PR issue-link checks.
- Document the Agent and Model fields.
- Bump `timetug-shared` to 2.1.7 to address a crashing issue.

### 3.0.0 - 2026-11-16

- Move TimeTug to the shared Rust calendar engine used by the Windows app.
- Keep existing accounts, settings and data across the upgrade.
- Shrink the widget extension binary by removing the engine copy.
- Bundle third-party licence notices in the app, reachable from About.
- Accept the localhost redirect host during Microsoft sign-in.
- Extend the Privacy Policy and Terms to cover the Windows app.

### 2.2.1 - 2026-11-04

- Make expanded merged event cards readable.

### 2.2.0 - 2026-11-04

- Consume `calendar-connectors` and `timetug-shared` from their own repositories and add automated dependency
  bump pull requests.
- Record Binary Companion LLC as the copyright holder and licensor.
- Harden the dependency bump workflow and release checks.
- Move the app to the shared engine and add the sandbox, App Group state and single-instance behaviour.

Earlier releases are listed on the [Releases page](https://github.com/binary-companion/timetug/releases).
