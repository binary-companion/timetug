# 0024: Remote inference only by explicit per-provider opt-in

Status: accepted, 2026-12-25. Policy only: no released or unreleased TimeTug build can send anything to a remote provider yet. Supersedes the "It must be on-device" sentence of [0009](0009-duplicate-detection-and-on-device-inference.md); the rest of 0009 stands.

## Context
The duplicate judge runs only where an on-device model exists. Many Macs and most Windows PCs have none, so they get rules only. [#169](https://github.com/binary-companion/timetug/issues/169) proposes third-party providers (OpenAI, Anthropic, TypeSafe's Jev) with the user's own API key. That sends calendar data off the device, which 0009 ruled out.

## Decision
- Remote inference is permitted **only** by explicit opt-in, recorded per provider. Turning on duplicate judging, or opting in to one provider, grants nothing to another.
- The default stays on-device first with no network use. With no provider opted in, inference makes no network request.
- Unavailability, withdrawn consent, a timeout, a rate limit, a rejected key, a refusal, off-format output or any other provider error degrades to **rules only**. It never produces a merge, and there is no fallback to another provider or model.
- Withdrawing consent, or the provider becoming unavailable, cancels work already in flight.
- A provider gets only the typed duplicate decision (`timetug.same_appointment.v1`): the fixed question and choices, the two event titles (each cut to 256 bytes), the start and end offsets and the overlap, in minutes. No notes, attendees, locations, calendar or account names, absolute dates or past corrections. Adding a field needs a new decision here and a privacy policy change first.
- The user's API key lives in the Keychain (Mac) or Windows Credential Locker (Windows), goes only to that provider, and never reaches logs, diagnostics, settings files or error messages.
- Requests go from the user's computer to the provider. Binary Companion runs no relay and receives nothing.
- Remote judging ships as a Beta, off by default.

## Before the first build that can send
All of these land with or before the capability, not after it:
- `site/public/privacy.html`: move the "Planned" section into the description of what the app does, and revise the sentences it makes untrue (the on-device-only statements, sharing and AI training under "What TimeTug does not do").
- `site/public/terms.html`: "It runs entirely on your Mac or PC".
- `Apps/macOS/Resources/PrivacyInfo.xcprivacy`: declare user content collected (other user content), linked to the user, not used for tracking, for app functionality. Apple counts data as collected when a partner can keep it longer than it takes to serve the request, and a provider's retention is not under our control. Confirm the manifest key names and whether Apple's definition of third-party partner covers a provider reached with the user's own key.
- The App Store Connect privacy answers, to match the manifest.
- The widget manifest does not change: widgets run no inference.

## Consequences
- The engine's provider registry must allow a remote provider to be selected when, and only when, its consent is recorded. Today it never selects one.
- A remote judgment sees less than the on-device prompt does, so it can answer "unsure" more often.

## Amendment 2026-12-26: the Mac direct download can send

The engine (timetug-shared) holds consent and cancellation; the Mac supplies the HTTPS exchange, the key (Keychain, id
`inference:<provider>`), the model name and Settings, in `Apps/macOS/Sources/EngineAdapters/RemoteInference*.swift`.
Local ceilings are 20 requests a minute and 200 a day. The App Store build leaves the feature out until its App Store
Connect privacy answers cover it; the shared privacy manifest already declares the data.
