# Dependency management

This page describes how TimeTug selects, obtains, pins, tracks and updates its dependencies.

## Selection

- TimeTug uses the platform frameworks (AppKit, SwiftUI, EventKit, Security/Keychain, WidgetKit) and a small set of
  third-party dependencies.
- The portable calendar engine and the calendar connector crates are maintained in the sibling repositories
  `binary-companion/timetug-shared` and `binary-companion/calendar-connectors`. They are selected for reuse because
  TimeTug for macOS and TimeTug for Windows share that code.
- Other runtime dependencies are the `KeyboardShortcuts` Swift package and, for direct-download builds, `Sparkle`
  for updates. A new third-party dependency requires maintainer review for need, licence and maintenance status.
- Tests use the Swift test frameworks and the check scripts in `scripts/ci/`. Their pinned Python prerequisite is
  `scripts/ci/requirements-test.txt`.

## Obtaining and pinning

- The app's package versions are pinned exactly in `Apps/macOS/project.yml`:
  - `timetug-shared` 3.4.0 (with the exact Swift package version and XCFramework binary target checksum),
  - `KeyboardShortcuts` 3.1.0,
  - `Sparkle` 2.10.0.
- The local Swift packages under `Packages/` have committed `Package.resolved` files. SwiftPM uses these lockfiles
  to resolve `timetug-shared` to a fixed revision and version.
- The app's generated Xcode project is not committed. `xcodegen` regenerates it from `project.yml`, and the exact
  versions in that file are the source of truth for the app build.
- Rust crate versions inside the shared engine are pinned in the `Cargo.toml` and `Cargo.lock` files of
  `timetug-shared`, not in this repository.
- Builds and tests use the repository's pinned toolchain and lockfiles; do not replace an exact version pin with
  a floating range.

## Tracking and updating

- Dependabot opens weekly pull requests for GitHub Actions updates. The configuration is in
  `.github/dependabot.yml`.
- The dependency bump workflow opens pull requests when `timetug-shared` or `calendar-connectors` publishes a new
  release. The pin scripts and architecture checks keep `project.yml`, `Package.swift` files and other version
  references consistent. See `AGENTS.md`.
- `scripts/ci/check-shared-pins.py`, `scripts/ci/check-architecture.sh` and the workflow contract checks run in CI
  and reject inconsistent or unexpected pins.
- Every dependency change goes through a pull request and the required CI checks. Security findings from
  OSV-Scanner and Semgrep are handled under [vulnerability-management.md](vulnerability-management.md).
- Release SBOMs (CycloneDX JSON) are generated from the compiled artifacts so consumers can inspect the
  components present in each release.
