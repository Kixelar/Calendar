# TODO

Screen numbers refer to docs/design/mockup.html; the month, week and day views follow docs/design/views.html.

## Stage 1: Google + views
- [x] 01.1 Welcome, 01.2 Connect Google, 01.3 Choose calendars, 01.4 Sync progress
- [x] 02.1 Year, 02.2 Month, 02.3 Week, 02.4 Day, 02.5 Search
- [x] Views rework after docs/design/views.html (confirmed by the owner, 2026-11-01)
- [x] Google Cloud project + `config.json` (owner, docs/GOOGLE.md), fonts (owner)
- [x] Offline cache of events (JSON files per year in the app support folder)

## Stage 2: events
- [x] 03.1 Event details, 03.2 New / edit event (repeat, reminder, time zone, guests), 03.3 Custom repeat
- [x] 03.4 Invite guests, 03.5 Received invitation (reply)
- [x] 06.1 Empty day, 06.2 Delete event, 06.3 Sync conflict

## Stage 3: calendars and settings
- [x] 04.1 Calendars, 04.2 Add calendar, 04.3 Holidays, 04.4 Share calendar, 04.5 Shared with you
- [x] 05.1–05.8 Settings, appearance, notifications, accounts, data & privacy, help, about
- [x] 05.4 background sync when the app is closed (JobScheduler, SyncJob.kt), "Wi-Fi only"
- [x] 04.2 / 05.5 import an .ics file into a Google calendar (2026-11-01)
- [x] 05.5 export the shown calendars to an .ics file (2026-11-01)
- [x] 04.2 "Subscribe to address" (.ics / webcal): own calendar refreshed hourly by the app (2026-11-01)
- [x] 05.5 app lock: fingerprint, face or screen lock code (2026-11-02)
- [x] Marker shape menu (24 shapes) from the calendar list and 04.5 (2026-11-02)
- [-] 05.8 update check: not planned (owner, 2026-11-15): releases carry source code only, no APK, so there is nothing
      to download and install. The screens stay in lib/screens/update.dart (home card, full screen, About row) for
      anyone who builds APK releases from a fork: fill `Store.update` and wire "Download and install".
- [x] 05.4 "On this device": full local calendars (agreed 2026-11-02, done 2026-11-08). Plan, in steps:
      1. [x] local calendars and events (no repeat), views, search, reminders, widgets, .ics import/export (2026-11-08);
      2. [x] repeating local events with exceptions (this / following / all) (2026-11-08);
      3. [x] without a Google account: holidays (public Google holiday .ics) and address subscriptions into local calendars (2026-11-08).
      Decided: no moving events between Google and local; losing local data on uninstall is an accepted risk.

## Stage 4: Android extras
- [x] 07.1/07.2 Home screen widgets, following the app theme (confirmed on the phone)
- [x] 07.3 Event notifications
- [x] Release signing key, app icon
- [x] Glyph interface on Nothing phones (Lights.kt, Glyph Developer Kit), not run on a Glyph phone
  - [ ] Check on a real Nothing phone: lights from the background (the kit's README says "only foreground
        applications"), strip order top/bottom, the matrix toy and its preview image

## Stage 5: languages and onboarding (owner, 2026-11-02)
- [x] 8 languages: Polish, English, German, Spanish, French, Italian, Portuguese, Dutch (2026-11-08, not checked by
      native speakers); later maybe Czech, Slovak, Swedish, Danish, Finnish, Turkish (owner to decide)
- [x] Onboarding: language panel first, step bars on every panel instead of "Step 1 of 3", no "Skip" (2026-11-08)

## Lighter on the API (owner, 2026-11-15)
- [x] Incremental sync with sync tokens: fetch only calendars that changed (2026-11-15)
- [x] Changed single events applied from the sync's change list, no year fetch (covers the app's own saves too)
- [x] `fields` on event lists (smaller answers); calendar list at most every 6 h on automatic refreshes
- [ ] Measure start time and scrolling on the phone (profile build in the owner's terminal; Gradle fails from Claude)

## Review and motion (owner, 2026-12-09)
- [x] The ten code review fixes, snooze renamed, export hint, changed occurrences in .ics, 20 MB download cap
- [x] Animations in the app (lib/motion.dart)
- [ ] Check the animations on the phone (smoothness, nothing too slow or busy) and the snooze after opening the app
- [ ] Maybe: widgets cross-fade when they redraw (ViewFlipper in RemoteViews), only if the owner wants it after seeing the app
- [ ] README version badge to the release version at the next merge into `main` (still `2026.11.08-dev`)

## At the end
- [ ] Terms and privacy policy texts, support address; then 05.6 contact rows, 05.8 terms rows, welcome screen caption
- [ ] First release: merge `dev` into `main`, tag, GitHub Release (only when the owner says so)

## Not doing
- 04.5 "Ask for edit rights" and 05.5 daily backup: dropped (owner, 2026-11-02).
- Launcher icon with today's date: Android only allows it by switching between up to 217 icon aliases, which moves or
  removes the home screen icon on many launchers; dropped (owner, 2026-11-08).
- 03.5 "Add to" another calendar and "Propose another time", 04.4 "Invited" state: the Google Calendar API has no way to do these.
- Google Tasks (owner, 2026-10-31).
- For now: CalDAV / Outlook / iCloud, holiday filters and name days (04.3) (owner).
