# macOS manual checklist
Run before a release, and after touching overlay, status item or scheduling code.

- [ ] First launch with no opted-in calendars opens Settings.
- [ ] Denying calendar access shows the orange banner with a working "Open System Settings" link.
- [ ] Popover: ended events greyed, in-progress bold with dot, all-day shows "All day".
- [ ] Takeover fires at lead time on every connected display; lead time 0 fires at start.
- [ ] On a real takeover, Join opens the link and closes the overlay; Return joins; Esc dismisses; Snooze re-fires later. (Settings' "Test tug" Join only closes the overlay; it never opens the sample URL.)
- [ ] Overlay covers a full-screen app and follows display plug/unplug.
- [ ] Takeover backdrop is a blurred navy layer: windows and Calendar content behind it are not readable. With Reduce Transparency on it is a solid navy.
- [ ] Primary display shows the puppy hero, a big countdown (soft blue, turning orange with a gentle pulse under a minute), "Starting now" (orange) and "Started N min ago" (red-orange); details line shows time range, calendar and people count.
- [ ] Join, the Snooze menu (1, 5, 10 minutes) and Dismiss all work; Return joins (dismisses when there is no link), Esc dismisses, 1/5/0 snooze 1/5/10 minutes, and the hint line lists only what applies.
- [ ] Other displays mirror the countdown and title with the app icon and "Dismiss on your main display", and no buttons.
- [ ] VoiceOver announces the meeting when the takeover appears and focus starts on Join (Dismiss without a link).
- [ ] Reduce Motion: no fade-in and no countdown pulse.
- [ ] Sleep the Mac through a meeting start; on wake with the meeting in progress the overlay appears with "Started N ago".
- [ ] Changing the system clock/timezone recomputes the schedule.
- [ ] A meeting at 12:05 AM with a 10 min lead fires at 11:55 PM and does not repeat after midnight.
- [ ] Declined, all-day and non-opted-in events never take over. Solo events (no other attendees) take over unless "Require other attendees" is on.
- [ ] Menu bar modes: icon only, next meeting (long titles truncated), countdown only.
- [ ] Launch at login toggle works.
- [ ] Settings sidebar order is General, Appearance, Accounts, Calendars, Tug Rules; General's hub has "About" and "Software Update" drill-down rows plus "App" and "Shortcut" sections; Appearance has its own pane with Menu Bar Text, Popup Cards, and Light/Dark/Auto tile groups.
- [ ] Left-click popup: it is only as tall as its content (one event = short popup; many events scroll the list under a fixed header, max about 520 pt); light and dark both look right.
- [ ] Popup header shows the weekday, the date and "N meetings left" ("No meetings today" when empty, with the puppy empty state); the gear button opens Settings.
- [ ] Event cards use the real calendar colors; the current meeting shows a "Now" pill and a progress bar; the next meeting has the blue border and an orange "in 3h 40m" countdown; finished meetings stay readable.
- [ ] The Join button on the next or current meeting (labelled Zoom / Google Meet / Teams / etc.) opens the link and closes the popup.
- [ ] Popup footer shows the lead time ("Tugs you 1 min before", "Tugs you at start").
- [ ] Right-click the menu bar icon: About TimeTug (own window, follows Light/Dark), Check for Updates…, separator, Settings…, separator, Quit TimeTug. The About window shows logo, version and Done.
- [ ] Appearance Auto/Light/Dark changes Settings, the popover and the About window; Auto follows the OS setting (the takeover overlay stays dark).
- [ ] Settings > Appearance > Popup Cards: switch Glass (macOS 26+) / Frosted / Solid and open the popup: cards change live; with Reduce Transparency on the cards are solid.
- [ ] About window is readable in both Light and Dark appearance (logo lockup, tagline pill, version, Done).
- [ ] Calendars pane lists calendars grouped by account (section header per account, "Other" when unknown) under pinned "Calendar / Tug / Show in list" column headers; checkboxes line up under the headers, also after scrolling.
- [ ] With VoiceOver on, each calendar checkbox is announced with the calendar name ("Tug for <name>", "Show <name> in list") and Space toggles it; checkboxes are reachable with Tab/keyboard navigation.
- [ ] Tug Rules "Lead time" is a menu picker ("At start", "1 minute", ... "30 minutes"); a previously saved odd value (e.g. 7 minutes) still appears and is selected.
- [ ] Turning on "Require a video link" shows the orange "Meetings without a link won't tug you." note; turning it off hides it.
- [ ] Menu bar icon turns to the blue-tile color puppy within 10 minutes of a tug-worthy meeting and returns to the idle puppy after Join/Dismiss or when the meeting ends. The idle puppy is the light version on a light menu bar and the dark version on a dark one, and switches when the menu bar appearance changes (change the wallpaper or Light/Dark setting to check). Settings > Appearance > Menu Bar Text tiles show the same puppy.
- [ ] With Xcode (or any app) frontmost on the same display, right-click the icon: Settings and About open in front of it.
- [ ] With Xcode full-screen on a display, invoke Settings/About from that display: they appear over it in the current Space.
- [ ] With two displays, Settings/About open on the display whose menu bar icon you clicked.
- [ ] Settings > General > Shortcut: record a shortcut; from another app press it: the popup appears under the menu bar icon and takes keyboard focus. Press it again: the popup closes.
- [ ] Clear the shortcut with the recorder's ✕: pressing the old combination no longer does anything. A system-reserved combination shows the library's warning.
- [ ] Dismiss a takeover, then quit and relaunch the app during the meeting: no second takeover for it.
- [ ] Launch the app 10 minutes into a meeting that qualifies: no takeover for it.
- [ ] Delete or decline a meeting right before its takeover is due: no takeover appears.
- [ ] Edit a meeting's title after its takeover: no second takeover. Move its time: a new takeover appears for the new time.
- [ ] Two meetings starting together: the second takeover appears after you dismiss the first.
- [ ] Ledger file does not grow: after several days of use `~/Library/Application Support/TimeTug/takeover-ledger.json` only contains recent meetings.
- [ ] Installer DMG (from a CI artifact or a release): opening it shows a cream window with the TimeTug icon on the left, the Applications shortcut on the right, a blue arrow between them and "Drag TimeTug to Applications"; no toolbar, sidebar or status bar.
- [ ] Dragging TimeTug onto Applications copies the app (it then launches from /Applications); Eject works afterwards and the mounted volume shows the TimeTug icon.

## General tab and Appearance
- [ ] Settings sidebar shows General, Appearance, Accounts, Calendars, Tug Rules in that order.
- [ ] Settings > General > About pushes the About sub-page with a working back button; content matches the standalone About window (right-click menu bar icon → About TimeTug).
- [ ] Settings > General > Software Update pushes the Software Update sub-page with a working back button; Check for Updates, Automatic updates and Beta updates all work as before.
- [ ] Settings > Appearance: Menu Bar Text tiles change the real menu bar, Popup Cards tiles change the real popup's card style, and Light/Dark/Auto tiles change the app's appearance; verify all three groups in both light and dark system appearance.
- [ ] Sidebar search reveals controls correctly: a Software-Update-related query lands inside the Software Update sub-page (not just the General hub); an Appearance-related query lands on the Appearance pane.
- [ ] With VoiceOver on, the Menu Bar Text and Popup Cards tiles read sensible labels, including selected state.

## Updates
- [ ] Settings > General > Software Update shows the current version, Check for Updates, Automatic updates and Beta updates.
- [ ] Right-click the menu bar icon: the menu has "Check for Updates…".
- [ ] Against a test appcast (`defaults write com.timetug.app SUFeedURL <url>`; the feed needs a validly EdDSA-signed item): a newer stable item is offered; a beta item is offered only with Beta updates on; turning it off and checking again offers only stable. Afterwards `defaults delete com.timetug.app SUFeedURL`.
- [ ] Installing an update relaunches the app and widgets still load (team-signed build).

## Duplicate detection (beta)
- [ ] Settings > Calendars: the on-device intelligence toggle is off by default and shows a Beta badge.
- [ ] With it off, "Scott: Doctor" vs a detailed entry for the same appointment stay separate.
- [ ] Supported-device smoke for the typed Apple Local route (issue #263; needs a Mac with Apple Intelligence on macOS 26, not run in CI): with it on, a labeled pair of same, different and unsure fixtures each ends merged, kept apart or pending as expected; turning the setting off, or Apple Intelligence off, while a judgement runs produces no merge; after toggling Apple Intelligence (or the model finishing its download) the status line and the duplicate finder follow within about 30 seconds, on activating the app, or on reopening Settings, with no relaunch; on a Mac whose device is not eligible it says the Mac can't run the model).
- [ ] With it on and Apple Intelligence available, the pair merges and shows "Merged with Apple Intelligence".
- [ ] "Unmerge all" (card menu or right-click) splits it, and it stays split after relaunch.
- [ ] "Merge with..." on a separate look-alike merges it and shows "Merged manually".
- [ ] Right-clicking anywhere on a card, including its empty space and in the glass style, opens the menu; two events that overlap in time offer "Merge with..." on both cards, even on the same calendar or when they start hours apart. Two back-to-back events (one ends as the other starts) do not. After merging, the pair stays merged after relaunch, and a same-calendar merge does not merge other days' events with the same titles.
- [ ] On a Mac without Apple Intelligence, the status line says rules only and nothing is merged by the model.
- [ ] A merged meeting takes over exactly once.
- [ ] A merged meeting with a longer placeholder copy: the list shows the longer time range; the takeover fires at the appointment's start when a copy has a conference link, otherwise at the longer copy's start.
- [ ] A merged card shows a chevron with "Merged with Apple Intelligence · N events" (or "N events merged"); clicking expands one row per distinct event across the full card width, below the header and Join button. Each row has its full wrapping title, calendar/account and own time range, then a separate row with a trailing Split off button and a copy count when above one. VoiceOver identifies the copy shown on the card. The popup grows and shrinks with it.
- [ ] Expand a merged card with long titles and calendar/account names, with Join present, in light and dark and Glass/Frosted/Solid styles: titles and details wrap without ellipses or overlap. Tab reaches the visible Split off buttons; VoiceOver reads their event and copy count. A large group scrolls under the fixed popup header without making the popup taller than its existing screen limit.
- [ ] Hovering the merged-events line shows the titles joined with " + ".
- [ ] Identical copies alone (same title and time on several calendars) show as one plain card: no chevron, no badge, no "Unmerge all".
- [ ] With a placeholder merged into identical copies, "Split off" on the placeholder row leaves the copies merged and the placeholder as its own card; it stays that way after relaunch.
- [ ] Three identical copies plus a placeholder show two rows; "Split off" on the copies row (3 copies) leaves the placeholder as its own card and the copies merged. The Split off button reads correctly with VoiceOver ("Split off: <title>, 3 copies").
- [ ] "Forget learned corrections" resets decisions and clears cached AI verdicts.

## Widgets and controls (needs a team-signed build)
- [ ] Set up local signing once: `~/.config/timetug/signing.xcconfig` (see [operations](../development/runbooks/operations.md)), run `xcodegen generate --spec Apps/macOS/project.yml`, then a `clean` build/Run in Xcode. Confirm `codesign -d --entitlements - TimeTug.app` shows the `YYA6ZKMD36.com.timetug.shared` group on the app and on `PlugIns/TimeTugWidgets.appex`.
- [ ] Add each widget and size from the widget gallery: Next Up small and medium, Today medium and large.
- [ ] Widgets show real meetings with the right calendar colours.
- [ ] Next Up advances to the next meeting at a meeting's start and end without reloading the widget.
- [ ] Today dims meetings that have already ended (visible on the large widget, or on the medium widget when the day has at most 2 meetings; medium shows 2 rows).
- [ ] Deleting `agenda-snapshot.json` from `~/Library/Group Containers/YYA6ZKMD36.com.timetug.shared/` makes the widgets show the placeholder; it recovers when the app next publishes.
- [ ] Clicking a widget with a meeting that has a Join link opens the link; without one it just activates the app.
- [ ] Each of the three controls (Skip All Day Events, Use Intelligence, Enable Tug) flips the matching Settings toggle and behaves as expected (Enable Tug: no takeover fires while off; it starts on).
- [ ] Toggling each setting in Settings updates the matching control in Control Center.
- [ ] An ad-hoc build runs normally, with no widgets loading and no crash.
- [ ] Settings > Accounts has "Apple Calendar (this Mac)" with its switch as its own control above the accounts box, and the box holds only the signed-in accounts and a `+ −` bar (see "One accounts list" below). Turning the switch off removes the Apple calendars from Calendars and the popup; turning it back on restores them with their Tug/Show choices intact.
- [ ] With Calendar access denied in System Settings, the Apple Calendar control says "Calendar access is off" and "Open System Settings" opens the Calendars privacy pane.
- [ ] (Needs the Google client) `+` > Google opens the browser; after signing in the account appears with its email as status "Connected" and its calendars appear in Calendars under that email. Cancel during "Waiting for your browser…" leaves nothing behind.
- [ ] Adding a second Google account works; adding the same account again says it is already added and leaves no extra Keychain item.
- [ ] Select an account and `−`, confirm: its calendars and their Tug/Show choices disappear, the Keychain item (service com.timetug.app.credentials) is gone, and relaunching does not bring it back.
- [ ] Relaunch: Google accounts reconnect with no browser and no prompt.
- [ ] Revoke TimeTug at myaccount.google.com/permissions: within a minute the account shows "Sign in again"; clicking it and signing in as the same account restores it and edits made in Google appear within about a minute (the change listener restarted). Signing in as a different account is refused.
- [ ] Edit an event's title in Google Calendar: the popup shows the new title within about a minute.
- [ ] An all-day event created in Google in another time zone (for example a Tokyo calendar) appears on the same calendar date in the popup here, and an Apple all-day event created in another zone still appears on its date.
- [ ] A meeting cancelled in Apple Calendar (an Exchange or iCloud invite the organizer cancelled, still shown struck through there) is gone from the popup and never takes over.
- [ ] An Exchange or iCloud invite whose attendee has no mailto address (a `urn:uuid:` or principal URL) prompts for Contacts once, without delaying the popup; after allowing, the attendee's email appears and copies of the meeting merge on the shared attendee. Denying Contacts leaves the popup working and never asks again.
- [ ] A meeting present in both Apple Calendar and a direct Google account merges into one popup entry.
- [ ] Calendar write smoke (before releasing a change to the write API): `TIMETUG_LIVE_EVENTKIT=1 swift test --package-path Packages/EventKitSource --filter eventKit` passes (the filter is `eventKit`, not `Live`), and the Google smoke test (see [operations](../development/runbooks/operations.md)) passes and leaves no "TimeTug write smoke" events behind.
- [ ] Google sign-in opens the system sign-in sheet by default. After `defaults write com.timetug.app oauth.useBrowser.v1 -bool true`, the next sign-in opens the default browser with the client ID in the address bar and ends on the "You're signed in" page; `defaults delete com.timetug.app oauth.useBrowser.v1` restores the sheet.

## One accounts list
Spec: [one accounts list](../superpowers/specs/2026-11-02-shared-accounts-list-design.md) (L1 to L10). ADR [0021](../decisions/0021-one-accounts-list.md).
- [ ] Settings > Accounts shows, in light and in dark, the Apple Calendar control ("Apple Calendar (this Mac)", its status words and its switch) as its own bordered row above one bordered box. The box holds the accounts (provider mark, name, status words), a divider, and a bar with `+` and `−`; Apple Calendar is not inside it. With no accounts the box's list area says "No accounts yet. Choose + to add one." and the Apple Calendar control above is unaffected. There are no cards, tiles or per-row "..." menus.
- [ ] `+` opens a menu in this order: Microsoft, Google, iCloud, iCal link, Other CalDAV; then a separator and a "Coming soon" group of Fastmail, Todoist, Zoom and Webex, all dimmed. A kind this build has no client id for (Google or Microsoft without the xcconfig) is dimmed with "isn't set up in this build" and the warning line "This build is missing configuration..." shows under the box.
- [ ] Google sign-in from `+` still uses the system sign-in sheet, which closes itself; Cancel under the box during "Waiting for your browser..." leaves nothing behind. While it runs `+`, `−`, the Apple Calendar switch and every "Sign in again" button are dimmed.
- [ ] Nothing is selected when the pane first opens and `−` is dimmed. Click an account: `−` enables. Click `−`: "Remove name?" asks with "Its calendars will no longer appear and their Tug and visibility choices are forgotten."; Cancel is the default button and removes nothing; Remove removes it, the row leaves, and the selection moves to the row now in its place (else the one before it, else none).
- [ ] With an account selected and the list focused, the Delete key asks the same question. With nothing selected Delete does nothing.
- [ ] An account that needs signing in shows the status "Sign in again" in orange with a warning triangle (not colour alone) and a "Sign in again" button in its row; the button signs in again as before.
- [ ] The Apple Calendar switch off and on keeps the calendar choices (Calendars pane). Clicking in the Apple Calendar control never selects anything in the box and leaves `−` as it was. With Calendar access denied the control says "Calendar access is off" and "Open System Settings" opens the Calendars privacy pane; the link is hidden while the switch is off.
- [ ] VoiceOver: the Apple Calendar control is one group named "Apple Calendar" containing its switch, which reads "Use Apple Calendar", and "Open System Settings" (when shown; its hint says it opens the Calendars privacy settings). Each account row is one element that reads "Provider, name, status" (and the unreadable-recurrence warning when there is one) and offers the actions "Sign in again" (when it applies) and "Remove"; the list exposes which row is selected; `+` reads "Add account"; `−` reads "Remove account" with the selected name in its hint and is dimmed with nothing selected; After a removal VoiceOver says "name removed"; after a sign-in adds an account it says "name added"; a failed sign-in's message is announced.
- [ ] Full Keyboard Access: Tab reaches the Apple Calendar switch (and "Open System Settings" when shown), then the list (arrow keys move the selection; Delete asks to remove), then `+` (Space opens the menu; arrows and Return choose) and `−`; the remove dialog's default is Cancel.
- [ ] Increase Contrast and Reduce Motion: the box, the selection and the warning state stay readable; nothing animates beyond the system's.

## iCal link accounts
- [ ] Settings > Accounts > `+` lists "iCal link" (after iCloud, before Other CalDAV), and no "Meetup / Soon" entry.
- [ ] Choosing it opens the credential sheet with one masked "iCal link" field and the Meetup help text and link.
- [ ] A link copied from Meetup (Your events > Add to calendar) signs in; the account is named "My Meetups (www.meetup.com)" and its RSVP'd events appear in the popup, with recurring ones expanded.
- [ ] A bad address (`file:///...`, plain `http://`, a pasted file path) shows a plain message in the sheet and adds no account.
- [ ] A Meetup link you have regenerated or revoked: the account shows it needs signing in; "Sign in again" with the new link restores it; the sheet says "iCal link was not accepted." for a dead link.
- [ ] RSVP to a new Meetup: after at most 15 minutes the event appears without relaunching.
- [ ] Removing the account removes its calendars and the Keychain item (Keychain Access: no TimeTug entry for it).
- [ ] Events further than a week ahead do not appear for an iCal link account; a weekly Meetup shows its occurrences within the week, and a series that has ended or has not started yet does not appear.

## Diagnostics
- [ ] With an iCal link account added, Settings > Accounts > Diagnostics > Copy Diagnostics, then paste: the text starts with the app version, macOS version and generation time, and shows `icalsub.fetchCompleted` and `icalsub.feedParsed` lines. It contains no link (nor part of one) and no event titles.
- [ ] Clear, then Copy Diagnostics and paste: only the header remains.
- [ ] `log show --predicate 'subsystem == "com.timetug.app" AND category == "icalsub"' --info --last 5m` lists the same entries (private values show as `<private>`).
- [ ] An iCal link feed with an unreadable RRULE shows a small subdued warning triangle after the status text of that account in Settings > Accounts; hovering it shows "Some repeating events from this link use a rule TimeTug can't read, so they may not appear." (VoiceOver reads the same). A clean feed shows no triangle; after the feed is fixed and refreshed it disappears.
- [ ] Searching Settings for "diagnostics" or "logs" opens the Accounts pane.

## Sandbox
Run on a team-signed build. Watch denials while testing: `/usr/bin/log stream --style compact --predicate 'eventMessage CONTAINS "deny(" AND eventMessage CONTAINS "TimeTug"'` (use the full path: `log` is a zsh builtin). Known harmless denial: `system-info vfs.disk-space`.
- [ ] Launches, shows the menu bar icon, no other denial in the log.
- [ ] Apple Calendar: access prompt appears once; events show.
- [ ] Google sign-in (loopback redirect) completes and events show.
- [ ] Microsoft sign-in completes and events show.
- [ ] iCloud and Other CalDAV sign-in complete.
- [ ] iCal link account added and polled.
- [ ] A takeover appears for a test event (Settings > Test Tug) and its Join button opens the browser.
- [ ] Widgets and the Control Center controls update from the app.
- [ ] Settings changes survive quitting and relaunching; accounts survive too.
- [ ] Launch at login toggle works.
- [ ] Settings > Software Update > Check for Updates reaches a test appcast, and an update from the unsandboxed 1.x installs.

## Engine cutover (Rust engine, phase 6)
The engine inside the app changed from the Swift libraries (`timetug-shared` and `calendar-connectors` 1.x) to the Rust engine (`TimeTugKit` 2.x). Nothing a person sees should change; the automated side (app and package tests, the synthetic upgrade test from the Swift engine's data, the sandboxed App Store build) runs in CI. This section is what only a person with real accounts and a real Mac can check. Use a beta build with the OAuth client ids (`configuring-local-app-builds` skill), and the last Swift release (v2.2.1) installed first so the upgrade in the last item is a real one. Mirrors section 8 of the Windows checklist; a failed item is an issue, and the cutover release is not published while one is open.

- [ ] **Each account kind, added and refreshed.** Add, one after the other: Google (browser sign-in), Microsoft (browser sign-in), iCloud (app-specific password), an iCal link and Other (CalDAV). Each shows "Connected" with its calendars and its meetings in the popup. Change a meeting on each calendar from another device (new title, moved time, added, deleted) and wait for the refresh: the popup and menu bar follow, the moved meeting's tug moves with it, and no account turns to "Sign in again" or an error without cause.
- [ ] **Apple Calendar on and off, with the system prompt.** On a Mac where TimeTug has no Calendar access (`tccutil reset Calendar com.timetug.app` first), turning "Apple Calendar (this Mac)" on shows the macOS permission prompt; Allow shows the Apple calendars and their meetings; Don't Allow leaves the switch off with the "Open System Settings" row. Turning it off hides the Apple calendars and keeps their Tug and visibility choices; turning it on again brings them back.
- [ ] **Takeover fire, Join, Snooze, Dismiss.** For each of four test events, the takeover fires at the lead time on every display, then: Join opens the link and closes the overlay; Snooze (1, 5 or 10 minutes) fires again later; Dismiss closes it and it does not come back; closing it by starting the meeting elsewhere does not leave it stuck. No takeover fires twice for one meeting.
- [ ] **Sleep across a start.** Sleep the Mac through a meeting start and wake it with the meeting in progress: the overlay appears with "Started N min ago", once.
- [ ] **Time-zone change.** Change the time zone in System Settings with the app running (and once while it is quit): meeting times and the next takeover move to the new zone without relaunching.
- [ ] **Merge and unmerge.** The same meeting on two calendars shows once with the merged badge; Unmerge splits it, Merge again joins it, and the choice survives quitting and relaunching.
- [ ] **Widgets and Control Center.** Next Up and Today widgets show the same meetings as the popup and update after a refresh; the Control Center controls change the setting and the app follows.
- [ ] **Third-party notices.** About > "Third-party notices" (the About window and Settings > General > About) opens the notices, with the TimeTug engine licence, the KeyboardShortcuts licence and the engine's crate list including the UniFFI (MPL-2.0) section; `TimeTug.app/Contents/Resources/Licenses/` has the three files.
- [ ] **Sparkle update from the last Swift release.** With v2.2.1 installed and every account kind, the settings (menu bar mode, appearance, lead time, Tug rules, merged choices, shortcut) and Apple Calendar on, update to the beta through Settings > Software Update. Afterwards: every account is still there and refreshes without signing in again, every setting is unchanged, today's takeovers that already fired do not fire again, merged and unmerged choices are kept, widgets still work.
