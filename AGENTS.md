# Rules for coding agents

Thinkline is a private Mac app. These rules apply to every change.

## What this product is

Five macOS apps share one SQLite database. Thinkline Core (bundle id `app.thinkline.core`) is the only writer. Line, Focus, Map, and People read. Until the apps are signed with an Apple Developer account, they share `~/Library/Application Support/Thinkline` and talk to Core over the Unix socket in that folder. Other apps send writes over that socket and subscribe for change notifications. Core records voice notes into that folder and transcribes them with whisper.cpp, or with on-device Apple Speech when the model is not there. XPC and the App Group `group.app.thinkline` come back with signing. They open records with `thinkline://` links. The shared code lives in the Swift package `Packages/ThinklineKit`.

Private entries, health data, and People data never go to a cloud AI. Cloud AI stays off until the owner turns it on for a job, and even then those three kinds of data stay on the Mac.

## Module boundaries

Dependencies point downward only. A module may depend on modules below it. Nothing depends on an app. Apps may depend on the package.

```
TLModel
  TLStore, TLIPC, TLSpeech, TLEmbed, TLAI, TLCapture,
  TLCorrelation, TLFocus, TLPeople, TLExport
    TLExtract        depends on TLModel and TLAI
    TLLinking        depends on TLModel and TLEmbed
    TLTestSupport    depends on TLAI (tests and doubles only)
    TLDesign         depends on TLModel, and only on macOS
```

`TLDesign` is the shared UI module. `Package.swift` leaves it out of the Linux build. Any Apple-only import inside a module that still builds on Linux must be wrapped in `#if canImport(...)`.

Do not change the records in `TLModel` or the provider protocols in `TLAI` unless the ticket says so.

## How to change code

- Keep each file under about 400 lines. Split a file that is growing past that.
- New behaviour needs a test in that module's test target. `swift test --package-path Packages/ThinklineKit` must pass on Linux.
- Do not add a dependency whose licence is GPL or AGPL. The licence check fails the build on those. Any other new package must be added to `Tools/dependency-licenses.json` with its SPDX licence id, and `THIRD_PARTY_NOTICES.md` must be regenerated with `python3 Tools/check_licenses.py --write`.
- Prefer MIT, Apache-2.0, or BSD. Do not add STTextView or ffmpeg. The database library is GRDB (MIT).
- Do not copy code from the old Rust + Tauri prototype. It is a source of ideas only.
- Do not commit API keys, notes, recordings of real people, or signing certificates.
- The Xcode project is generated. Change `project.yml`, not a hand-edited `project.pbxproj`.
