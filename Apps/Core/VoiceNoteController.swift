import Foundation
import TLCapture
import TLIPC
import TLModel
import TLSpeech
import TLStore

/// Records a voice note, transcribes it, and writes one timeline entry.
@MainActor
final class VoiceNoteController {
    private let commands: CoreCommands
    private let directory: URL
    private let server: CoreSocketServer
    private let onChange: () -> Void
    private let recorder = VoiceRecorder()
    private let hotkeys = VoiceHotkeyCenter()
    private var choice: SpeechLanguageChoice
    private var hotkey: VoiceHotkey

    var isRecording: Bool { recorder.isRecording }
    var speechChoice: SpeechLanguageChoice { choice }
    var voiceHotkey: VoiceHotkey { hotkey }

    init(commands: CoreCommands, directory: URL, server: CoreSocketServer, onChange: @escaping () -> Void) {
        self.commands = commands
        self.directory = directory
        self.server = server
        self.onChange = onChange
        choice = SpeechLanguageSetting.load(from: directory)
        hotkey = VoiceHotkey.load(from: directory)
        hotkeys.onPress = { [weak self] in
            self?.toggle()
        }
        hotkeys.register(hotkey)
    }

    func toggle() {
        if recorder.isRecording {
            let pcm = recorder.stop()
            onChange()
            guard pcm.count >= WavAudio.sampleRate / 2 else {
                NSLog("Thinkline Core ignored a voice note shorter than a quarter of a second.")
                return
            }
            let wav = WavAudio.encode(pcm: pcm)
            let transcribing = String(localized: "voice.transcribing")
            let downloading = String(localized: "voice.downloading")
            let failed = String(localized: "voice.failed")
            let choice = choice
            let interface = commands.interfaceLanguage()
            Task {
                await self.finish(
                    wav: wav,
                    choice: choice,
                    interface: interface,
                    transcribing: transcribing,
                    downloading: downloading,
                    failed: failed
                )
            }
        } else {
            Task { await self.start() }
        }
    }

    func updateHotkey(_ shortcut: VoiceHotkey) {
        hotkey = shortcut
        try? shortcut.save(to: directory)
        hotkeys.register(shortcut)
        onChange()
    }

    func updateChoice(_ next: SpeechLanguageChoice) {
        choice = next
        try? SpeechLanguageSetting.save(next, to: directory)
        onChange()
    }

    func stopWithoutTranscribing() {
        guard recorder.isRecording else { return }
        let pcm = recorder.stop()
        onChange()
        guard pcm.count >= WavAudio.sampleRate / 2 else { return }
        let wav = WavAudio.encode(pcm: pcm)
        guard let relative = try? RecordingStore.save(wav, in: directory) else { return }
        if let change = try? commands.createVoiceNote(
            transcript: String(localized: "voice.failed"),
            language: commands.interfaceLanguage(),
            audioRelativePath: relative
        ) {
            server.notify(change)
        }
    }

    private func start() async {
        guard await VoicePermissions.microphone() else {
            NSLog("Thinkline Core does not have permission to use the microphone.")
            return
        }
        do {
            try recorder.start()
            onChange()
        } catch {
            NSLog("Thinkline Core could not start the microphone: \(error)")
        }
    }

    private func finish(
        wav: Data,
        choice: SpeechLanguageChoice,
        interface: Language,
        transcribing: String,
        downloading: String,
        failed: String
    ) async {
        guard let relative = try? RecordingStore.save(wav, in: directory) else {
            NSLog("Thinkline Core could not save the recording.")
            return
        }
        guard let created = try? commands.createVoiceNote(
            transcript: transcribing,
            language: interface,
            audioRelativePath: relative
        ) else {
            return
        }
        server.notify(created)
        let audio = directory.appendingPathComponent(relative)
        let outcome = await transcribe(
            audio: audio,
            choice: choice,
            interface: interface,
            downloading: downloading,
            entryID: created.id
        )
        let text = outcome?.text ?? failed
        let language = outcome?.language ?? interface
        if let updated = try? commands.updateTranscript(id: created.id, text: text, language: language) {
            server.notify(updated)
        }
    }

    private struct Heard {
        var text: String
        var language: Language
    }

    private func transcribe(
        audio: URL,
        choice: SpeechLanguageChoice,
        interface: Language,
        downloading: String,
        entryID: String
    ) async -> Heard? {
        guard let executable = whisperExecutable() else {
            NSLog("whisper.cpp is not built. Run Tools/build-whisper.sh, then rebuild Core. Using Apple Speech.")
            return await appleHeard(audio: audio, language: choice.language ?? interface)
        }
        let cli = WhisperCLI(executable: executable)
        var detected: Language?
        var detectionFinished = choice != .automatic
        if choice == .automatic {
            if await ensure(SpeechRouting.whisperTurboID, downloading: downloading, entryID: entryID),
               let model = optionalModel(SpeechRouting.whisperTurboID)
            {
                detected = try? await Task.detached {
                    try cli.detectLanguage(audio: audio, model: model)
                }.value
            }
            detectionFinished = true
        }
        let needed = SpeechPlanner.requiredModel(
            choice: choice,
            detected: detected,
            detectionFinished: detectionFinished
        )
        _ = await ensure(needed, downloading: downloading, entryID: entryID)
        let plan = SpeechPlanner.plan(
            choice: choice,
            detected: detected,
            detectionFinished: detectionFinished,
            availableModels: SpeechModels.installedModelIDs(in: directory)
        )
        let language = plan.forcedLanguage ?? detected ?? interface
        if plan.backend == .whisper, let modelID = plan.modelID,
           let model = optionalModel(modelID)
        {
            if let text = try? await Task.detached { () -> String in
                try cli.transcribe(audio: audio, model: model, language: plan.forcedLanguage)
            }.value, !text.isEmpty {
                return Heard(text: text, language: language)
            }
            NSLog("Thinkline Core could not transcribe with whisper.cpp. Trying Apple Speech.")
        }
        return await appleHeard(audio: audio, language: language)
    }

    private func appleHeard(audio: URL, language: Language) async -> Heard? {
        guard let text = try? await AppleSpeech.transcribe(audio: audio, language: language),
              !text.isEmpty
        else {
            return nil
        }
        return Heard(text: text, language: language)
    }

    private func ensure(
        _ modelID: String,
        downloading: String,
        entryID: String
    ) async -> Bool {
        if SpeechModels.isInstalled(modelID, in: directory) {
            return true
        }
        let progress = DownloadMarks()
        let commands = self.commands
        let server = self.server
        do {
            try await ModelDownloader.fetch(modelID: modelID, into: directory) { fraction in
                let mark = Int(fraction * 10)
                guard progress.claim(mark) else { return }
                let text = "\(downloading) \(mark * 10)%"
                if let change = try? commands.updateTranscript(id: entryID, text: text, language: .english) {
                    server.notify(change)
                }
            }
            progress.close()
        } catch {
            progress.close()
            NSLog("Thinkline Core could not download the speech model: \(error)")
            return false
        }
        return SpeechModels.isInstalled(modelID, in: directory)
    }

    private func optionalModel(_ modelID: String) -> URL? {
        let url = SpeechModels.fileURL(for: modelID, in: directory)
        return SpeechModels.isInstalled(modelID, in: directory) ? url : nil
    }

    private func whisperExecutable() -> URL? {
        if let bundled = Bundle.main.url(forAuxiliaryExecutable: "whisper-cli"),
           FileManager.default.isExecutableFile(atPath: bundled.path)
        {
            return bundled
        }
        return WhisperExecutable.resolve()
    }
}

private final class DownloadMarks: @unchecked Sendable {
    private let lock = NSLock()
    private var last = -1
    private var closed = false

    func claim(_ mark: Int) -> Bool {
        lock.lock()
        defer { lock.unlock() }
        if closed || mark == last {
            return false
        }
        last = mark
        return true
    }

    func close() {
        lock.lock()
        closed = true
        lock.unlock()
    }
}
