# Contributing to TimeTug

Thanks for helping. TimeTug is a macOS menu bar app that takes over the screen shortly before a meeting.

## Build and test
Requires Xcode 26 or newer and [XcodeGen](https://github.com/yonaskolb/XcodeGen) (`brew install xcodegen`).

```bash
swift test --package-path Packages/CalendarApple              # Apple connector adapters
swift build --package-path Packages/EventKitSource            # Apple Calendar adapter
xcodegen generate --spec Apps/macOS/project.yml               # generate the (git-ignored) Xcode project
xcodebuild -project Apps/macOS/TimeTug.xcodeproj -scheme TimeTug -destination 'platform=macOS' build
xcodebuild -project Apps/macOS/TimeTug.xcodeproj -scheme TimeTug -destination 'platform=macOS' test
```

Window, overlay and status item behavior is verified by hand: `docs/manual-tests/macos-checklist.md`.

## Repository layout
- `Packages/EventKitSource`: Apple Calendar adapter (macOS only).
- `Packages/CalendarApple`, `Packages/AppleIntelligenceInference`: Apple adapters for the connector library and the on-device model.
- The portable engine (Rust: core logic, the calendar bridge and the engine) is its own repository, [binary-companion/timetug-shared](https://github.com/binary-companion/timetug-shared); a change to it is a pull request there, followed by a pin bump here.
- `Apps/macOS`: AppKit/SwiftUI shell; the Xcode project is generated from `Apps/macOS/project.yml`.
- `artwork/`: brand images (not open source, see Licensing).
- `docs/`: architecture, decision records (`docs/decisions/`), manual tests, release process.
- `scripts/`, `.github/`: CI and release automation.

## Boundaries
Core (in `timetug-shared`) answers "what and when": events, policies, scheduling, link detection. It has no UI, no Apple-only imports,
no third-party dependencies and no display strings, and time is always passed in (`now: Date`). Every Core
behavior gets a test, written first.

Source packages (like `EventKitSource`) adapt one calendar provider to Core's model and contain no UI. The app
is the composition root: it owns windows, the menu bar, settings and credential storage, and formats
everything the user sees. Dependencies point toward Core. Details: `docs/architecture.md`.

## Adding a calendar source
Implement `CalendarSource` in a new package under `Packages/`, return only Core's model, and register it in the
app. See "Adding a calendar source" in `docs/architecture.md`.

## Commits and pull requests
- Small, focused changes with a clear reason. Conventional-style subjects (`feat:`, `fix:`, `docs:`, `ci:`, `chore:`) are appreciated.
- Record significant decisions as an ADR in `docs/decisions/`.
- Fill in the pull request template. CI must pass, including the DCO, SCA and SAST checks.
- Add or update tests for behaviour changes and run the relevant tests from [README.md](README.md) and `AGENTS.md`.

## Developer Certificate of Origin (DCO)
Every commit must assert that you have the right to submit it under the project licence. Add a sign-off
trailer matching your commit author identity:

```sh
git commit --signoff
# or, to add it to the last commit:
git commit --amend --signoff
```

The trailer looks like `Signed-off-by: Your Name <you@example.com>`. The `.github/workflows/dco.yml` check
rejects a pull request when any non-merge commit lacks a matching sign-off. By signing off, you certify the
Developer Certificate of Origin at https://developercertificate.org/.

## Working with AI agents
Agent-assisted contributions are welcome. Agents and humans alike should read `AGENTS.md` first; it has the rules and commands.

## Other project policies
- [GOVERNANCE.md](GOVERNANCE.md): roles, responsibilities and access review.
- [SUPPORT.md](SUPPORT.md): supported releases and how to get help.
- [SECURITY.md](SECURITY.md): private vulnerability reporting and security policies.
- [docs/dependency-management.md](docs/dependency-management.md), [docs/vulnerability-management.md](docs/vulnerability-management.md) and [docs/secrets-management.md](docs/secrets-management.md): dependency, security-fix and secret handling policies.

## Licensing
Source code is source-available under MIT with the Commons Clause (`LICENSE`), which blocks selling the
software or offering it as a paid product or service; contributions are accepted under the same license. By
submitting a contribution, you also agree the maintainer may relicense your contribution, alone or as part of
the project, under different terms in the future (for example, moving a component to a different license or
repository). The brand artwork (`artwork/` and the artwork-derived images in the app's asset catalog) is all
rights reserved and not source-available; see `artwork/LICENSE.md`. Do not submit third-party artwork you do
not have the right to license.
