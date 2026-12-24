# Cue — PLAN

The full plan (product outline, decisions, roadmap) lives in the
"Executive-Function Assistant — Product Plan & Roadmap" doc. This file is the
in-repo checklist: updated at the end of every work session.

## Now: Holiday buffer (Dec 21, 2026 – Jan 3, 2027)

No new features: bug fixes only, or nothing. No milestone branch is open.
Next milestone: M2 · Getting-ready plans (Jan 4–17). It starts with a design session
with Shannon; don't open branch `m2` before he signs off that design.

## Done: M1 · "You have to leave in 18 minutes" (Dec 7–20, 2026)

Accepted by Shannon on 2026-12-23 with build 0.0.1 (3). Built on branch `m1`, merged
to `main` and tagged `m1-done`. Scope was frozen on Dec 8.

Frozen scope:
- Shift source: EventKit (iOS 17 full access). Shannon picks one calendar in
  Settings; every timed event in it is a shift; other calendars and all-day events
  are ignored. Reads 14 days ahead. Shifts keep their EventKit identity (event
  identifier, plus occurrence start for repeating events).
- Places: saved places with a name and a fixed commute. "Work" (10 min) is created
  on first launch as the default place. An event uses a place when its location
  contains the place's name (case-insensitive); otherwise the default, and the Why?
  says so.
- Settings: shift calendar, places and commutes, default place, prep buffer
  (default 45 min), wake-up runway (default 10 min). On the phone only, behind a
  repository protocol.
- Leave math: leave = shift start − commute; get ready = leave − prep buffer;
  wake = get ready − wake-up runway.
- Engine skeleton: all 8 pipeline steps in the Domain layer, one action (Leave),
  beliefs record their source, injected clock.
- Home card, one thing at a time: evening before (from 5 PM) "Tomorrow 7:00 shift.
  Set your alarm for 5:55."; shift day "Start getting ready at 6:05. Leave at
  6:50."; "Leave in 18 minutes" countdown; "Leave now."; otherwise next shift and
  wake time, or "No shifts in the next 14 days"; setup problems with a fix button.
- Why?: event (title, date and time, calendar), place and commute (and whether it
  was the default), prep buffer, wake-up runway, and the times they produce.
- Two Time Sensitive notifications per shift ("Start getting ready", "Leave now"),
  reconciled with stable identities on open, foreground, setting change and
  calendar change. Settings shows "Last checked" and notifications queued.
- Accepted limit: a shift added while Cue is closed gets notifications only when
  Cue is next opened (no background refresh).

Done when (all five confirmed by Shannon on 2026-12-23):
- [x] For 5 real shifts, the leave time was within 5 minutes of what he'd have chosen
- [x] Why? shows the event, commute, prep buffer and wake-up runway it used
- [x] "Start getting ready" and "Leave now" both arrive with the phone locked
- [x] The evening before a shift, the home card tells him the right alarm time
- [x] An event in a different calendar is ignored

If M1 runs past Dec 27 (50% over): cut (1) several places → one Work place, then
(2) the evening card → wake time on the normal card. Don't extend.

## Done: Phase 0 · Setup (Nov 16–22, 2026)

- [x] Key decisions made (iPhone, Swift + SwiftUI, on-phone data, model adapter for AI, one repo, shifts in calendar, name: Cue; App Store name "Cue | Doxle", home-screen label "Cue")
- [x] GitHub repo created (slpcc63/cue)
- [x] Swift package with the domain layer (Belief, Confidence, Unknown) and tests
- [x] PLAN.md, NEVER-DO.md and .compass files in repo
- [x] Claude Code installed on Shannon's Mac, working in this repo
- [x] `swift test` passes on the Mac (first compile of this code)
- [x] iPhone app target created (bundle ID `com.slpcc63.cue`), placeholder "Next" card
- [x] TestFlight script adapted from Prism's (`Scripts/archive-testflight.sh`, `Docs/TestFlight.md`)
- [x] App record in App Store Connect, renamed "Cue | Doxle" on 2026-11-16 (Shannon, in the web UI)
- [x] Build 0.0.1 (1) uploaded via the TestFlight script (2026-11-14, from `1ac5790`)
- [x] Build 0.0.1 (1) processed and added to Owner Testing in App Store Connect > TestFlight
- [x] Build 0.0.1 (2) with the approved icon uploaded via the TestFlight script (2026-11-16, from `07e00cc`)
- [x] Build 0.0.1 (2) installed with the approved icon (`assets/cue/cue-guiding-ribbon-v1.png`) on the home screen, label "Cue" (confirmed by Shannon 2026-12-07)
- [x] Cue opens on Shannon's iPhone from TestFlight (build 1, placeholder icon; confirmed by Shannon 2026-11-16)

Phase 0 is complete.

## Done: Prism P1 · Reminders and P2 · V0 hardening

Prism P1 is complete, and Shannon signed off Prism V0 on 2026-12-07. See the Prism
tab in the plan doc.

## Daybreak as a parts bin

Decided 2026-11-14: Cue is a fresh start, not a continuation of Daybreak/AWA
([slpcc63/adaptive-workday-assistant](https://github.com/slpcc63/adaptive-workday-assistant)).
Daybreak's `Sources/WorkdayCore` holds decision logic that was tested on Shannon's
iPhone in September. Port a piece only when the current milestone needs it, with its
tests, adapted to Cue's layers:

| Cue milestone | Daybreak source to reuse |
| --- | --- |
| M1 Leave time | `CalendarPipeline.swift`, `AlertReconciliation.swift` (departure math, stable alert identities) |
| M2 Getting ready | `PreparationPlan.swift`, `ShiftAttentionPlan.swift` (routines, per-shift states) |
| M3 Real durations | `RecoveryAndActivity.swift` (p80 duration history, Can I Start?) |
| M4 Running Late | `RecoveryAndActivity.swift` (critical → important → optional fit) |

Never copy Daybreak's app layer or UI wholesale; never change Daybreak's repo.

## Architecture

Same layering as Prism (slpcc63/pulse): Features (SwiftUI) → Services → Domain,
with Persistence behind repository interfaces. Time and notifications are
injected so the engine is testable. The Domain layer imports Foundation only.
Every belief records its source, so Prism can plug in later as a source.

## Rules of the road

1. One milestone at a time; scope freezes the day it starts.
2. New ideas go to the Parking lot in the plan doc; reviewed only at a gate.
3. Design just in time: ≤1 hour before each milestone.
4. Done = ticked on Shannon's phone, not "code written".
5. 50% over the time box → cut scope, don't extend.
6. Branches: `main` + one `m<N>` branch per milestone, merged when done, then tagged.
7. Every session ends with a handoff and this file updated.

## Session log

- 2026-11-14: Phase 0 started with an Expo skeleton.
- 2026-11-14: Switched to Swift + SwiftUI to match Prism. Expo files removed;
  domain package added. This code has not been compiled yet: the first `swift test`
  runs on the Mac.
- 2026-11-14: Prism's V0 milestones scheduled before Cue M1; Cue dates moved back two weeks (M1 Dec 7–20, Gate B ends Apr 25).
- 2026-11-14: First compile on the Mac: `swift test` passes (5 tests, 3 suites) with
  Xcode 26.6's toolchain (`DEVELOPER_DIR`, since `xcode-select` points at Command
  Line Tools). Added `.swift-format` (4-space indent) and fixed lint. Added the iPhone
  app target (`Cue.xcodeproj`, `Cue/App`) with the placeholder Next card and a
  placeholder icon; Debug simulator and unsigned Release device builds succeed, and
  the card renders in the iOS 26.5 simulator. Adapted Prism's TestFlight script.
  Remaining for Phase 0: App Store Connect record, first upload, install on iPhone.
  Committed and pushed as `75768fd`.
- 2026-11-14: App Store Connect record created by Shannon. Build 0.0.1 (1) archived
  from `1ac5790` and uploaded to TestFlight (upload succeeded, processing). Build
  number raised to 2 on `main`.

- 2026-11-16: Build 0.0.1 (1) processed and added to Owner Testing; Shannon
  installed it from TestFlight and it opens on his iPhone. Phase 0's only open
  item is the approved app icon.

- 2026-11-16: Installed the approved Cue icon (`cue-guiding-ribbon-v1.png`, approved
  2026-11-15; scaled 1254→1024, opaque RGB, no rounded corners; readable at 120 px).
  Branding edition: Doxle brand guide of 2026-11-16; no exceptions. `swift test`
  and the Release device build pass. Build 0.0.1 (2) archived from `07e00cc` and
  uploaded ("Upload succeeded", processing). Build number raised to 3 on `main`.
- 2026-11-16: Store name changed to "Cue | Doxle". CLAUDE.md branding rule added (approved by Shannon).
- 2026-12-07: Shannon confirmed build 0.0.1 (2) installed with the approved icon.
  Phase 0 complete. Prism P1 complete; Prism V0 signed off by Shannon.
- 2026-12-16/17: M1 started on branch `m1` (from clean `main` at `368bafb`).
  Built the whole frozen scope:
  - **Domain** (Foundation only): `CueClock` (injected time), `Shift` and
    `ShiftSelection` (Daybreak's ordering start → end → title → identity, and dedupe
    by identity; only timed events in the picked calendar), `Place`/`CueSettings`/
    `SettingsRepository`, `PlaceMatcher`, `LeavePlan` (the leave math),
    `NotificationPlanner` (two notifications per shift, stable IDs
    `cue.shift.<identity>.get-ready|leave`, never in the past, soonest 64 kept),
    `NotificationReconciler` (Daybreak's desired → cancel obsolete → verify →
    schedule missing → verify, FIFO gate), `CueEngine` (8 steps; detect, score,
    interrupt and deliver do real work; learn is an honest no-op), `HomeCard`
    copy and `WhyExplanation`. Beliefs now record `settings` and `default` sources.
  - **Persistence**: `UserDefaultsSettingsRepository` (JSON in UserDefaults).
  - **Services**: `EventKitShiftSource` (full access, calendar picker, identity
    from the calendar item identifier plus occurrence start for repeating events,
    as Daybreak did), `UserNotificationScheduler` (Time Sensitive, absolute UTC
    trigger), `NotificationPermissions`, foreground banner presenter.
  - **App**: home card (one thing, Why?, fix buttons), Why? sheet, Settings
    (calendar, places, default place, prep buffer, runway, notification state,
    Last checked, notifications queued). Refresh on open/foreground, setting
    change and `EKEventStoreChanged`. Permission is asked when Shannon picks the
    shift calendar, or from Settings. Time Sensitive entitlement added
    (`Cue/App/Cue.entitlements`); calendar usage text added.
  - **Debug-only demo mode** (`DemoMode.swift`, not in Release): launch arguments
    `-CueDemoNow`, `-CueDemoShift`, `-CueDemoReading`, `-CueDemoOpen` inject a
    clock and fake shifts for simulator checks.
  - Results: `swift test` passes (52 tests, 12 suites), including ported Daybreak
    tests (identical refreshes, changed time, removal, past alerts, distinct
    same-start events, midnight and month boundaries, concurrent refreshes) plus
    the decided example (7:00 shift → wake 5:55, get ready 6:05, leave 6:50) and a
    daylight-saving case. Debug simulator build and Release device build (unsigned)
    pass; `swift-format lint` is clean. Checked every home card state in the iOS
    27.2 simulator with an injected clock (next shift, evening, shift day, leave in
    18 minutes, leave now, no shifts, allow access, access off, pick calendar,
    calendar gone), plus Why?, Settings and dark mode.
  - No TestFlight upload yet (waiting for Shannon's go-ahead). Build number is
    still 3; the first M1 upload will be 0.0.1 (3).
  - Branding: Doxle brand guide (Nov 16), style guide and design system edition
    0.1, with the UI & Visual Polish Standards addendum (approved Dec 3). Applied:
    the approved dark surfaces (#0F111A canvas, #161926 card), no borders,
    monochrome SF Symbols, one primary button per card, single-line button labels.
    Exceptions and gaps: light mode uses iOS system grouped colors because the
    light values are still 0.1 proposals; buttons use the system accent (blue)
    because no Cue action color is approved; system font (proposed default).

- 2026-12-17: With Shannon's go-ahead, build 0.0.1 (3) archived from `ff86781` on
  `m1` and uploaded ("Upload succeeded", processing). The signed app carries the
  Time Sensitive entitlement (automatic signing enabled it; no portal step
  needed). Build number raised to 4 on `m1`.

- 2026-12-21: Prism and Cue ideas parked in a voice call; nothing built. Handoff:
  `handoffs/2026-12-21-prism-queue-handoff.md` in the Cue project files.
- 2026-12-23: Shannon confirmed M1 on his phone ("I've tested and verified everything
  is passing"), in reply to the list of remaining M1 checks. All five done-when items
  ticked; `m1` merged to `main` and tagged `m1-done`. The tag is not plain `m1`
  because that name would clash with the branch. PLAN.md changes only: no code change,
  no new build, tests not re-run.

## Handoff — where we left off (2026-12-23)

State: M1 is done, merged to `main` and tagged `m1-done`. Build **0.0.1 (3)** is the
accepted build. The next build number is **4** (builds 1, 2 and 3 are uploaded; never
reuse them).

Next steps, in order:
1. Until Jan 3: holiday buffer. Bug fixes only. Any fix needs Shannon's sign-off on
   its design first (his rule, Dec 21).
2. Before Jan 4: M2 design session with Shannon (an hour or less, only what M2 builds).
3. Jan 4: freeze the M2 scope here and open branch `m2` from `main`.

Known limits (accepted): no background refresh, so a shift added while Cue is
closed gets notifications when Cue is next opened. Cue does not ring an alarm.

### M1 phone test script (kept for reference)

Setup (once):
1. Open Cue. Tap **Allow Calendar Access**, then **Allow Full Access**.
2. Tap the gear (top right) to open Settings. Under **Shift calendar**, pick the
   calendar that holds your shifts. When asked about notifications, tap **Allow**.
3. Under **Places and commutes**, tap **Work** and set your real commute. Add other
   places if you work in more than one (a shift uses a place when the event's
   location contains its name).
4. Check **Prep buffer** (45 min) and **Wake-up runway** (10 min); change them if
   they don't fit you. Check that **Notifications** says On and **Time Sensitive**
   says On.

Test both notifications on a locked phone:
1. In the Calendar app, add a test event to your **shift calendar** that starts
   about 1 hour from now (for example 7:00 PM if it's now 6:00 PM). Not all-day.
2. To get the first notification sooner, set **Prep buffer** to 15 min in Cue's
   Settings. With a 10 min commute, "Start getting ready" comes 25 min before the
   event and "Leave now" 10 min before.
3. Open Cue. The card should say "Start getting ready at … Leave at …". Tap
   **Why?** and check the event, commute, prep buffer and wake-up runway.
4. In Settings > Status, **Notifications queued** should be at least 2 and **Last
   checked** should be just now.
5. Lock your phone and put it down. You should get "Start getting ready", then
   "Leave now", on the lock screen.
6. Afterwards, delete the test event and set Prep buffer back.

Check that another calendar is ignored:
1. Add an event in a **different** calendar (for example Home) starting in 2 hours.
2. Open Cue. The card should not mention it, and Settings > Status should not count
   new notifications for it.

The evening before a real shift, after 5 PM, open Cue: the card should say
"Tomorrow [time] shift. Set your alarm for [time]." Set that alarm in your alarm app.

### Parking lot ideas (not built)

- "Check now" button in Settings to refresh on demand.
- Note on the home card when notifications are off (today only Settings shows it).
- Show which calendar was checked on the "No shifts" card.
- Pick up a shift added while Cue is closed (background refresh) — M4 or later.

Notes for the next session:
- Always prefix `swift test` / `xcodebuild` / the TestFlight script with
  `DEVELOPER_DIR=/Applications/Xcode.app/Contents/Developer`.
- In the simulator, wait ~15 s after relaunching before a screenshot; quicker
  captures come out blank.
