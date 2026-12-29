# Thinkline

Thinkline is a private place on your Mac for voice notes, your life timeline, the one task you should focus on, an idea map, and the people in your life. It speaks English, Russian, and Hebrew.

The repository is public so you can read it. It is not open source. See [LICENSE](LICENSE): all rights reserved, no permission to reuse the code.

This repository is the foundation. Core lives in the menu bar and has no Dock icon. The apps share `~/Library/Application Support/Thinkline`. Core is the only writer of the SQLite database. Choose New note… in Core's menu and the note shows up in an open Line window. Start voice note records from the microphone, transcribes on this Mac, and Line shows the text. Line says so when Core is not running, and connects again when Core starts. Private, health, and People data never go to the cloud. The AI providers come in a later ticket.

## The five apps

| App | Bundle id | What it is for |
| --- | --- | --- |
| Thinkline Core | `app.thinkline.core` | Menu-bar helper. The only app that writes the database. Voice, transcription, and AI live here. |
| Line | `app.thinkline.line` | Your life on a timeline. |
| Focus | `app.thinkline.focus` | Reminders, the one current task, and time tracking. |
| Map | `app.thinkline.map` | An idea map, with suggested links. |
| People | `app.thinkline.people` | A private social CRM. |

They share `~/Library/Application Support/Thinkline` and open each other's records with links like `thinkline://person/some-id`. Core is the only writer. The other apps connect to Core's socket, `core.sock`, in that folder. The full design is in [docs/DESIGN.md](docs/DESIGN.md).

## What you need on a Mac

- An Apple silicon Mac with macOS 26 or newer.
- Xcode 26 or newer, from the Mac App Store. Open Xcode once and let it finish installing.
- [XcodeGen](https://github.com/yonaskolb/XcodeGen), which builds the Xcode project from `project.yml`. Install it with Homebrew:

```bash
brew install xcodegen
```

Swift comes with Xcode. You do not install it separately on a Mac.

## Build the apps

In the project folder:

```bash
xcodegen generate
open Thinkline.xcodeproj
```

In Xcode, choose the Line scheme at the top and press Run. Do the same for Focus, Map, and People. Each one shows a short placeholder in English.

For ThinklineCore, press Run and look at the menu bar, not the Dock. Core has no Dock icon. A brain icon appears in the menu bar. Click it for Start voice note, New note…, Open window, and Quit. Open window brings the placeholder in front of other apps.

Voice notes use whisper.cpp when `whisper-cli` is on this Mac. Build it with `brew install cmake` and `Tools/build-whisper.sh`, or install it with `brew install whisper-cpp`. The speech models are not in git. The first voice note downloads them into `~/Library/Application Support/Thinkline/models`, or you can put them there yourself:

```bash
mkdir -p "$HOME/Library/Application Support/Thinkline/models"
curl -L -o "$HOME/Library/Application Support/Thinkline/models/ggml-large-v3-turbo.bin" \
  https://huggingface.co/ggerganov/whisper.cpp/resolve/main/ggml-large-v3-turbo.bin
curl -L -o "$HOME/Library/Application Support/Thinkline/models/ggml-ivrit-large-v3-turbo.bin" \
  https://huggingface.co/ivrit-ai/whisper-large-v3-turbo-ggml/resolve/main/ggml-model.bin
```

The first file is Whisper large-v3-turbo, for English and Russian. The second is the ivrit.ai Hebrew model. If whisper.cpp or a model is missing, Core still records and uses on-device Apple Speech.

To see Russian or Hebrew, open the scheme editor, set the App Language under Run, and run again. The words change. Mirroring Hebrew so the text starts on the right is deferred. See [docs/DECISIONS.md](docs/DECISIONS.md).

The generated `Thinkline.xcodeproj` and the `Info.plist` files are not committed. `project.yml` is the source. After you pull new changes, run `xcodegen generate` again.

## Run the tests

The shared package can be tested without opening Xcode:

```bash
swift test --package-path Packages/ThinklineKit
```

On a Mac this also builds the shared UI module. On Linux that module is left out, because it uses SwiftUI.

## What runs automatically

Every pull request runs three checks:

1. **Linux package tests.** `swift test` for ThinklineKit.
2. **macOS apps and tests.** Generates the Xcode project, builds all five apps, and runs the package tests. On your Mac, Xcode signs them ad-hoc ("Sign to Run Locally") and leaves the sandbox off. The GitHub build turns signing off because it does not need a certificate.
3. **Dependency licence check.** Fails if a Swift package is GPL or AGPL, or if a new package has no licence written down.

## Licence check when you add a package

GPL and AGPL are not allowed. For any other package:

1. Add its SPDX licence id to `Tools/dependency-licenses.json`.
2. Regenerate the notice file:

```bash
python3 Tools/check_licenses.py --write
```

3. Commit both files.

## One-time GitHub settings

These need admin rights on the GitHub repository. An agent cannot turn them on for you.

1. Open the repository on GitHub, then **Settings → Branches → Add branch protection rule** (or **Rules → Rulesets**).
2. Apply it to `main`.
3. Require a pull request before merging.
4. Require these status checks to pass:
   - `Linux package tests`
   - `macOS apps and tests`
   - `Dependency licence check`

After the first pull request has run once, those check names appear in the list. GitHub does not show a check until it has run at least once.

## What is not here yet

The AI providers are a later ticket. The shared SQLite database, with keyword search, lives in `~/Library/Application Support/Thinkline`. An Apple Developer account is not needed yet. The apps sign themselves to run on your Mac, and they share a normal folder instead of an App Group. The App Group, the sandbox, and XPC come back before a public release.
