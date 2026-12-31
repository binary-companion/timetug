<p align="center">
  <img src="artwork/GitHub/timetug-readme-banner.png" alt="TimeTug: a tug when time needs your attention">
</p>

# TimeTug

[![CI](https://github.com/binary-companion/timetug/actions/workflows/ci.yml/badge.svg?branch=master)](https://github.com/binary-companion/timetug/actions/workflows/ci.yml)
[![OpenSSF Scorecard](https://api.scorecard.dev/projects/github.com/binary-companion/timetug/badge)](https://scorecard.dev/viewer/?uri=github.com/binary-companion/timetug)
[![OpenSSF Best Practices](https://www.bestpractices.dev/projects/19022/baseline)](https://www.bestpractices.dev/projects/19022)
[![OSPS Baseline](https://github.com/binary-companion/timetug/actions/workflows/osps-baseline.yml/badge.svg?branch=master)](https://github.com/binary-companion/timetug/actions/workflows/osps-baseline.yml)
[![License: MIT + Commons Clause](https://img.shields.io/badge/license-MIT%20%2B%20Commons%20Clause-blue.svg)](LICENSE)

A tug when time needs your attention. TimeTug lives in your macOS menu bar, lists today's meetings,
and takes over every screen shortly before a meeting starts, so you don't hyperfocus through it.

Created by [Scott O'Bryan](https://github.com/darkarena1). Website, downloads and privacy policy:
[timetug.binarycompanion.com](https://timetug.binarycompanion.com).

## Features
- Reads Apple Calendar (iCloud, Google and Exchange accounts added to macOS) via EventKit
- Merges the same meeting across calendars and accounts, so it shows (and tugs) once; see [Event merging](#event-merging)
- Full-screen takeover on every display at a configurable lead time (0 = "starting now"), with Join, Snooze and Dismiss
- Detects Zoom, Meet, Teams, Webex and similar links for a one-click Join
- Per-calendar Tug opt-in; never takes over for all-day events; always skips declined events; optional rules to require a video link or other attendees (both off by default)
- Menu bar icon turns color when a meeting is about to tug you
- Menu bar: icon only (default), next meeting, or countdown
- Light, Dark or Auto appearance
- Widgets: Next Up (small, medium) and Today (medium, large)
- Control Center controls on macOS 26: Skip All Day Events, Use Intelligence, Enable Tug (widgets and controls need a team-signed build)
- Enable Tug: one setting (Tug Rules, on by default) that, when turned off, stops all takeovers
- Optional global shortcut to show today's meetings

## Event merging
The same meeting often shows up on several calendars or accounts, sometimes with different titles. TimeTug
finds those duplicates across every calendar and account and merges them into one entry, so you see the meeting
once and it takes over only once.

- **Rules first.** Identical events merge. Events on different calendars that start and end close together
  merge when they share a conference link, invite, attendee or place. A clear conflict (a different room or a
  different meeting link), or two separate events on the same calendar, keeps them apart.
- **Apple Intelligence for the hard cases (Beta, off by default).** When nothing in the details settles it (for
  example a bare "Scott: Doctor" reminder and a detailed "Intermountain Health" appointment), TimeTug can ask
  your Mac's on-device Apple Intelligence model whether they are the same appointment. Turn it on in
  **Settings > AI**. It needs macOS 26 on a Mac that supports Apple Intelligence, runs entirely on your
  Mac (nothing is sent anywhere) and falls back to rules only when the model isn't available.
- **Or an AI service you choose (Mac direct download, off by default).** OpenAI, Anthropic or TypeSafe (Jev), with
  your own API key. TimeTug sends only the two titles, how far apart the events are and how long they overlap, and
  falls back to rules only on any error. See the [privacy policy](https://timetug.binarycompanion.com/privacy#external-ai).
- **You stay in control.** Merged entries show how they were merged ("Merged with Apple Intelligence" or
  "Merged manually") and expand to list each event with its calendar and time. Use **Split off** to pull one
  event out, **Unmerge all** to undo a merge, or **Merge with...** to join two events yourself. TimeTug
  remembers your corrections; **Forget learned corrections** in Settings clears them.
- **Timing.** A merged meeting shows the longer entry's time range. It tugs you at the start of the entry that
  has the video link, or at the longer entry's start if none does.

Details: `docs/decisions/0009-duplicate-detection-and-on-device-inference.md`.

## Install
With [Homebrew](https://brew.sh):

```bash
brew tap binary-companion/tap
brew trust binary-companion/tap
brew install --cask timetug
```

Current Homebrew refuses to load casks from a tap you have not told it to trust ("Refusing to load cask ... from untrusted tap"), so run `brew trust binary-companion/tap` once after tapping.

Or download the current stable `.dmg` from the [Releases page](https://github.com/binary-companion/timetug/releases),
open it, and drag TimeTug onto the Applications shortcut. The current stable release is signed and notarized;
open it normally from Applications.

## Build
Requires macOS 14+ to run and Xcode 26 or newer to build (needs [XcodeGen](https://github.com/yonaskolb/XcodeGen):
`brew install xcodegen`). The Liquid Glass style needs the macOS 26 SDK.

```bash
xcodegen generate --spec Apps/macOS/project.yml
```

```bash
xcodebuild -project Apps/macOS/TimeTug.xcodeproj -scheme TimeTug -destination 'platform=macOS' build
```

Core and engine logic tests live in the [timetug-shared](https://github.com/binary-companion/timetug-shared) repository (`cargo test --workspace --locked` there; the Mac app consumes it through the `TimeTugKit` Swift package).

Apple Intelligence adapter tests: `swift test --package-path Packages/AppleIntelligenceInference`

## Architecture
The portable engine (calendar logic, merge rules, takeovers; Rust, in the [timetug-shared](https://github.com/binary-companion/timetug-shared) repository, reached through `TimeTugKit`), `Packages/EventKitSource` (Apple Calendar),
`Packages/AppleIntelligenceInference` (on-device Apple Intelligence adapter for merging), `Apps/macOS` (the app).
See `docs/architecture.md`. Agents and contributors: read `AGENTS.md`.

## Third-party
Uses KeyboardShortcuts by Sindre Sorhus (MIT), the `calendar-connectors` library by Binary Companion LLC (MIT) and the `timetug-shared` package by Binary Companion LLC. The pinned `timetug-shared` 3.4.0 release is MIT with the Commons Clause; new `timetug-shared` releases use Apache-2.0 with a NOTICE file. See that repository's `LICENSE` and `NOTICE` for the exact terms of the version in use.
From the Rust engine release (phase 6 of the Rust engine program) the app also links the UniFFI runtime crates (`uniffi`, 0.32.2 and later), which are under the Mozilla Public License 2.0, through the `TimeTugEngineFFI` XCFramework, together with the permissively licensed Rust crates listed in that package's `THIRD-PARTY-NOTICES.md`. The licence was accepted on 2026-11-15; the crates are used unmodified, their source is at https://github.com/mozilla/uniffi-rs, and what the licence requires is in [`docs/licensing.md` of timetug-shared](https://github.com/binary-companion/timetug-shared/blob/main/docs/licensing.md). The MPL-2.0 covers only those crates' files, not this app.
The built app carries these notices: `TimeTug.app/Contents/Resources/Licenses/` holds `TimeTugEngine-THIRD-PARTY-NOTICES.md` (every crate in the engine, with licence texts), `TimeTugEngine-LICENSE`, `KeyboardShortcuts-LICENSE` and, when the engine package supplies one, `TimeTugEngine-NOTICE`, copied from the packages at build time (the build fails when a required file is missing), and the About window and Settings > General > About have a "Third-party notices" link that shows them.

## Status
Early development.

## Author
Created and maintained by Scott O'Bryan.

## Licensing
The source code is source-available under [MIT with the Commons Clause](LICENSE): you can read it, modify it,
and build it for your own use, but the Commons Clause withholds the right to sell the software or offer it as
a paid product or service. This is not an OSI-approved open source license.

The brand artwork is ALL RIGHTS RESERVED and is not covered by the source code license: the `artwork/`
directory and the artwork-derived images in `Apps/macOS/Resources/Assets.xcassets` (app icon, menu bar icons,
logo lockups, hero images). Please ask before reuse; see [artwork/LICENSE.md](artwork/LICENSE.md).

## Support, governance and security
- [SUPPORT.md](SUPPORT.md) - supported releases and how to get help.
- [GOVERNANCE.md](GOVERNANCE.md) - roles, responsibilities and access review.
- [SECURITY.md](SECURITY.md) - how to report vulnerabilities and security policies.
- [docs/release-verification.md](docs/release-verification.md) - how to verify release hashes, signatures and SBOMs.
- [docs/vulnerability-management.md](docs/vulnerability-management.md) - SCA/SAST policy and remediation deadlines.
- [docs/dependency-management.md](docs/dependency-management.md), [docs/secrets-management.md](docs/secrets-management.md) and [docs/threat-model.md](docs/threat-model.md) - dependency, secret and threat-model documentation.
