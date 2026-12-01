# Thinkline design summary

This is the short version of the product design, written 1 December 2026. The full document, with the research and the tables, is the [Thinkline design document v0.3](https://cursor.com/canvas/store-64e30a08-4d54-4060-a280-eea6906d7d2c/818650fa-a4df-4db3-9f3a-c35b63b3ad3a).

Decisions are logged in [DECISIONS.md](DECISIONS.md).

## What it is

Thinkline is one private place to dump a thought by voice. The note lands on a timeline of your life. AI may suggest a task, a reminder, or a link. Nothing is sent or acted on until you accept it. Focus always knows the single task you should be on now.

There is no Thinkline account and no Thinkline server. The Mac holds the data.

## The apps

Four apps plus a menu-bar helper ship together. Each app does one job.

- **Thinkline Core** captures audio with a global hotkey, transcribes it, runs AI, and is the only writer of the shared database. A voice note shows up live in Line.
- **Line** shows the timeline, search, and later the life-progress charts.
- **Focus** shows tasks, the current task, a timer, and spoken nudges.
- **Map** shows ideas and suggested links between notes.
- **People** shows a person, when you last spoke, and a nudge when someone is overdue.

Core writes the shared data in `~/Library/Application Support/Thinkline`. The other apps read. They send create, update, and complete requests to Core over a Unix socket in that folder (`core.sock`), and Core tells them when a record changes. Line shows the recent notes and updates while it is open. If Core is quit, Line says so and connects again when Core starts. Core also asks macOS to open it at login. A link such as `thinkline://person/<id>` opens the record in the right app.

Bundle ids: `app.thinkline.core`, `app.thinkline.line`, `app.thinkline.focus`, `app.thinkline.map`, `app.thinkline.people`. The apps are ad-hoc signed, with the sandbox off, until there is an Apple Developer account. The App Group `group.app.thinkline` and XPC come back with that account.

## Languages

English, Russian, and Hebrew are required, including a right-to-left layout for Hebrew. The interface follows the Mac language, or a per-app setting later. Each note aligns by its own language. Dates and numbers follow the locale. Search uses one multilingual embedding model, so a Russian query can find a Hebrew note.

## Speech and AI

You pick the models. The app ships with defaults.

| Job | Default |
| --- | --- |
| Speech, English and Russian | Whisper large-v3-turbo, through whisper.cpp |
| Speech, Hebrew | The ivrit.ai Hebrew fine-tune of Whisper large-v3-turbo |
| Embeddings | Qwen3-Embedding-0.6B (Apache-2.0) |
| Text model, 16 GB Mac | About a 9B model in LM Studio, 4-bit |
| Text model, 8 GB Mac | About a 4B model, or a cloud model |

LM Studio is a separate app you install. Core talks to its OpenAI-compatible server at `http://127.0.0.1:1234/v1`. A cloud provider uses the same API shape (the MacPaw/OpenAI client) with a base URL and a key you type. The key goes in the macOS Keychain, not the database.

Speech-to-text and embeddings run inside Core. English and Russian use Whisper large-v3-turbo. Hebrew uses the ivrit.ai model. The owner can pin a language or leave detection on. Apple Speech is the on-device fallback when a Whisper model is not available. The text model goes through the provider you picked. The iPhone iCloud inbox waits for a Developer ID.

Private entries, health data, and People notes never go to a cloud model, even if cloud is turned on for that job. An address other than localhost is labelled as cloud.

## What the AI is allowed to do

AI writes suggestions. It does not edit your records. You accept or dismiss. Statistics and "who should I contact" are ordinary code, not a language model. Link suggestions start from embedding similarity. A correlation is never described as a cause.

## Machines and shipping

An 8 GB Mac is supported with the smaller model or the cloud. 16 GB covers the local default. Minimum system is macOS 26.

Distribution is a direct download that updates itself with Sparkle. The App Store build comes later and will not include Sparkle.

## Shared package

`Packages/ThinklineKit` holds the shared code. Modules depend downward only (see [AGENTS.md](../AGENTS.md)). The shared UI module, `TLDesign`, is not built on Linux.

| Module | Job |
| --- | --- |
| TLModel | Records, ids, languages, and how sensitive a record is |
| TLStore | The shared folder, the SQLite database, full-text search, dependency edges, and task timing |
| TLIPC | The local socket to Core, change notifications, and `thinkline://` links between apps |
| TLCapture | Recording names, the 16 kHz WAV format, and the voice hotkey |
| TLSpeech | Which speech model a language uses, and the whisper.cpp command |
| TLEmbed | Embedding model id, and the rule that different models cannot be compared |
| TLAI | Provider location, and the privacy guard |
| TLExtract | The extraction request, checked by the privacy guard |
| TLLinking | Suggested links from similarity |
| TLCorrelation | Correlations that never claim a cause |
| TLFocus | Picking the one current task |
| TLPeople | Whether a person is overdue for contact |
| TLExport | A Markdown export of a note |
| TLTestSupport | A fake text generator for tests |
| TLDesign | Placeholder screen and right-to-left layout policy (Mac only) |

## Still open

These are not decided: notes that mix languages in one recording, Hebrew calendar dates next to Gregorian, also saving an Obsidian-style Markdown folder, and how many nudges a day is too many.

## Not in version 1

Windows, Android, Linux as a product, shared team spaces, a Thinkline cloud, AI that messages people for you, always-on listening, medical advice, and training our own models.
