# Cue

An executive-function assistant for iPhone that answers one question:
"What should I be doing right now?" — with exactly one recommendation and a Why?.

Sibling app: [Prism](https://github.com/slpcc63/pulse) collects observations;
Cue decides what to do next. Prism can later become one of Cue's evidence sources.

- Plan and checklist: [PLAN.md](PLAN.md)
- Rules we don't break: [NEVER-DO.md](NEVER-DO.md)

## Layout

| Path | Contents |
| --- | --- |
| `Cue/Domain` | Beliefs, shifts, places, leave math, decision engine, notification planner and reconciler. Foundation only. |
| `Cue/Persistence` | Phone-only settings storage behind the Domain's repository protocol |
| `Cue/Services` | EventKit (shift calendar) and UserNotifications adapters |
| `Cue/Tests` | Swift Testing suites |
| `Cue/App` | iPhone app (SwiftUI): home card, Why?, Settings |
| `Cue.xcodeproj` | iPhone app target (`com.slpcc63.cue`), uses the local package |
| `Scripts/archive-testflight.sh` | Signed Release archive and TestFlight upload ([Docs/TestFlight.md](Docs/TestFlight.md)) |


## Test

This Mac's `xcode-select` points at Command Line Tools, which lack Swift Testing,
so use full Xcode's toolchain:

```sh
DEVELOPER_DIR=/Applications/Xcode.app/Contents/Developer swift test
```

## Lint

```sh
xcrun swift-format lint -r Cue Package.swift
```
