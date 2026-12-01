# Decisions

A decision stays in this file even if a later one replaces it. New entries go at the top of the date, or under a new date.

## 2026-12-01

- A voice note is a timeline entry linked to its WAV file. Core records 16 kHz mono with AVAudioEngine. The default shortcut is Control-Option-Space, and the owner can change it from the menu. The choice is stored in the shared folder. English and Russian use Whisper large-v3-turbo through whisper.cpp. Hebrew uses the ivrit.ai fine-tune, with the language forced to Hebrew. Automatic detection uses large-v3-turbo first, then the Hebrew model when the clip is Hebrew. A pinned language skips detection. whisper.cpp v1.8.7 is MIT and is built with `Tools/build-whisper.sh`, because that release has no Swift package manifest. The ggml files download on first use into the shared folder and are not committed. The fixture clips in `Fixtures/audio` must transcribe at a word error rate of 20% or lower, which sits just above the worst published ivrit.ai score of 18.1%. The test skips when the models or the whisper.cpp tool are absent, so CI stays green. If whisper.cpp is not built or a model cannot be downloaded, Core uses on-device Apple Speech and does not send the recording to Apple. The iCloud Drive inbox for an iPhone Shortcut is deferred: watching that folder needs an iCloud entitlement, and this ad-hoc build has no Developer ID.
- Other apps do not write the database. They send create, update, and complete requests over `core.sock`, and Core does the write. Core then tells every subscribed app what changed. Line stays subscribed and shows the recent notes. If Core is not running, Line says so and connects again on its own when Core starts. Launch at login uses `SMAppService.mainApp.register()`, which is the app itself and does not need a Developer ID. macOS may still ask for approval under System Settings > General > Login Items. A separate login-item helper would need a Developer ID, so that path is not used. If registration throws on this ad-hoc build, add Thinkline Core there by hand. This agent cannot click that Settings screen.
- Core deletes `core.sock` when it quits. Starting Core also removes a leftover socket file before it listens, so a crash does not block the next launch. The sample record stays in the folder.
- A task stores urgency and importance as sliders from 0 to 1, a due date, an expected duration, the time already spent, and progress from 0 to 1. Time already spent grows when a timing session ends, and it can be edited. The timeline zone is computed, not stored. The start-by time is the due date minus the expected duration, so a long task becomes current, then fire, earlier. By default, current begins one expected duration before start-by (at least one hour), and fire begins at start-by. After the due date the task is expired, and it stays expired until it is completed, even if progress is set. Completing it late writes a Hall of Shame record: the task, the due date, the completion date, and how overdue it was. Finishing on time does not. The thresholds are `TimelineThresholds.standard` and a caller can pass different ones.
- The shared database is SQLite through GRDB (MIT), in the Application Support folder. Keyword search uses FTS5. A task, goal, event, or reminder can block another. An edge is `requires` (every blocker must be done) or one `alternative` group (one path is enough, and the other paths are dismissed when one is chosen or completed). An optional edge does not block. An edge that would make a cycle is rejected. The daily list for the user's current highest-priority item is only the startable leaves of that item's tree, so unrelated work stays off the list.
- Apple Developer enrollment stays deferred. The five apps are ad-hoc signed ("Sign to Run Locally") and the sandbox is off. They share `~/Library/Application Support/Thinkline`. Tests point that folder somewhere else with `THINKLINE_DATA_DIRECTORY`. There is no App Group yet. Core listens on the Unix socket `core.sock` in that folder, and Line, Focus, Map, and People connect as clients. Core is the only writer: a client cannot write the sample record. The App Group, the sandbox, and XPC come back in one ticket before a public release or the iPhone app.
- Core stays a menu-bar app with no Dock icon. Opening its window calls `activate(ignoringOtherApps:)` and orders the window in front. `NSApp.activate()` does not bring an `LSUIElement` app forward, so on macOS 27 the window stayed hidden behind the app the owner was using.
- The Hebrew right-to-left requirement still stands, but the on-screen fix is deferred. On a Mac, Line launched in Hebrew shows the Hebrew words, but the title, heading, and body stay on the left, the same as English. The layout tests only check a language flag, not the on-screen alignment. Fix this in a later ticket.
- Core's menu-bar icon is an AppKit status item, not SwiftUI's menu-bar scene. The SwiftUI one did not appear when Core has no Dock icon.
- The code is public on GitHub at `ConstantlyKosta/thinkline`, and it is not open source. Copyright (c) 2026 Konstantin Domnin. All rights reserved. No reuse is granted.
- Mac first. An iPhone companion comes second, starting as capture plus a web view.
- Four separate apps from the first release, plus the Thinkline Core menu-bar helper, on one shared data layer.
- Core is the only writer of the shared SQLite database. Line, Focus, Map, and People read. They send changes to Core.
- Bundle ids are `app.thinkline.core`, `app.thinkline.line`, `app.thinkline.focus`, `app.thinkline.map`, and `app.thinkline.people`. The shared folder will use the App Group `group.app.thinkline`.
- Apps open records with `thinkline://` URLs.
- English, Russian, and Hebrew are required for voice notes and the interface, including right-to-left layout. The interface uses leading and trailing edges, never left and right.
- The owner picks the speech-to-text model, the embedding model, and the AI provider. The app ships with recommended defaults.
- The AI provider is either LM Studio's OpenAI-compatible local server, or a cloud OpenAI-compatible API through the MacPaw/OpenAI client.
- Speech-to-text uses whisper.cpp. Hebrew uses the ivrit.ai Hebrew Whisper model. Embeddings and speech run inside Core.
- The default embedding model is Qwen3-Embedding-0.6B (Apache-2.0). EmbeddingGemma is optional only.
- 8 GB Macs are supported with a smaller (about 4B) local model, or the cloud. 16 GB is the comfortable local default (about a 9B model).
- Private entries, health data, and People data never go to a cloud AI.
- Rebuild in native Swift. The Rust and Tauri timeline prototype is a source of ideas only, and its code is not copied.
- Minimum system is macOS 26.
- Distribution is a signed direct download with Sparkle updates. An App Store build comes later, without Sparkle.
- The Xcode project is generated from `project.yml` with XcodeGen. The five app targets are Thinkline Core (menu-bar app, `LSUIElement`, no Dock icon), Line, Focus, Map, and People.
- Shared code is the Swift package ThinklineKit. Modules depend downward only. The shared UI module is not part of the Linux build.
- Link suggestions, correlations, the focus picker, and people cadence are separate modules (TLLinking, TLCorrelation, TLFocus, TLPeople), each with its own test.
- Dependencies must not be GPL or AGPL. CI fails the build if one is added.
- Logic is tested with `swift test` on Linux and on macOS. A file stays under about 400 lines.

Resolved the same day, and not reopened here: the product languages, four apps rather than one, a user-selectable cloud fallback, the 8 GB minimum Mac, the native Swift stack, direct download before the App Store, a public repository, and Qwen3-Embedding-0.6B as the default embedding model.

Not decided: mixed-language recordings, Hebrew calendar dates, an Obsidian-style Markdown folder, and how many nudges a day is too many.
