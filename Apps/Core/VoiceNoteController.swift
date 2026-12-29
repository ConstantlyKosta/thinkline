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
    private let recorder: any AudioCapturing
    private let hotkeys = VoiceHotkeyCenter()
    private var choice: SpeechLanguageChoice
    private var hotkey: VoiceHotkey

    var isRecording: Bool { recorder.isRecording }
    var speechChoice: SpeechLanguageChoice { choice }
    var voiceHotkey: VoiceHotkey { hotkey }

    init(
        commands: CoreCommands,
        directory: URL,
        server: CoreSocketServer,
        recorder: any AudioCapturing = VoiceRecorder(),
        onChange: @escaping () -> Void
    ) {
        self.commands = commands
        self.directory = directory
        self.server = server
        self.recorder = recorder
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
            finishRecording()
        } else {
            Task { await start() }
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

    private func start() async {
        guard await VoicePermissions.microphone() else {
            VoicePermissions.explainMicrophoneDenied()
            return
        }
        do {
            try recorder.start()
            onChange()
        } catch {
            NSLog("Thinkline Core could not start the microphone: \(error)")
        }
    }

    private func finishRecording() {
        let pcm = recorder.stop()
        onChange()
        guard pcm.count >= RecordingStore.minimumPCMBytes else {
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
            await self.complete(
                wav: wav,
                choice: choice,
                interface: interface,
                transcribing: transcribing,
                downloading: downloading,
                failed: failed
            )
        }
    }

    private func complete(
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
        let audio = RecordingStore.fileURL(relativePath: relative, in: directory)
        let heard = await transcribe(
            audio: audio,
            choice: choice,
            interface: interface,
            downloading: downloading,
            entryID: created.id
        )
        let text = heard?.text ?? failed
        let language = heard?.language ?? interface
        if heard == nil, !(await VoicePermissions.speech()) {
            VoicePermissions.explainSpeechDenied()
        }
        if let updated = try? commands.updateTranscript(id: created.id, text: text, language: language) {
            server.notify(updated)
        }
    }

    private func transcribe(
        audio: URL,
        choice: SpeechLanguageChoice,
        interface: Language,
        downloading: String,
        entryID: String
    ) async -> SpeechHeard? {
        let whisper = whisperEngine()
        await downloadNeededModels(
            choice: choice,
            downloading: downloading,
            entryID: entryID,
            interface: interface,
            whisperAvailable: whisper != nil
        )
        var heard = await runPipeline(audio: audio, choice: choice, interface: interface, whisper: whisper)
        if choice == .automatic, heard?.language == .hebrew, whisper != nil,
           !SpeechModels.isInstalled(SpeechRouting.hebrewModelID, in: directory)
        {
            await download(SpeechRouting.hebrewModelID, entryID: entryID, text: downloading, language: interface)
            heard = await runPipeline(audio: audio, choice: .hebrew, interface: interface, whisper: whisper)
        }
        return heard
    }

    private func runPipeline(
        audio: URL,
        choice: SpeechLanguageChoice,
        interface: Language,
        whisper: WhisperCLI?
    ) async -> SpeechHeard? {
        let pipeline = SpeechPipeline(
            whisper: whisper,
            apple: AppleSpeechTranscriber(),
            availability: SpeechAvailability(
                whisperCLI: whisper != nil,
                installedModels: SpeechModels.installedModelIDs(in: directory),
                appleSpeech: true
            )
        )
        return try? await pipeline.transcribe(audio: audio, choice: choice, interfaceLanguage: interface)
    }

    private func downloadNeededModels(
        choice: SpeechLanguageChoice,
        downloading: String,
        entryID: String,
        interface: Language,
        whisperAvailable: Bool
    ) async {
        guard whisperAvailable else { return }
        let modelID = SpeechPlanner.requiredModel(
            choice: choice,
            detected: nil,
            detectionFinished: choice != .automatic
        )
        await download(modelID, entryID: entryID, text: downloading, language: interface)
    }

    private func download(
        _ modelID: String,
        entryID: String,
        text: String,
        language: Language
    ) async {
        guard !SpeechModels.isInstalled(modelID, in: directory) else { return }
        markDownloading(entryID: entryID, text: text, language: language)
        do {
            try await ModelDownloader.fetch(modelID: modelID, into: directory)
        } catch {
            NSLog("Thinkline Core could not download the speech model: \(error)")
        }
    }

    private func markDownloading(entryID: String, text: String, language: Language) {
        if let change = try? commands.updateTranscript(id: entryID, text: text, language: language) {
            server.notify(change)
        }
    }

    private func whisperEngine() -> WhisperCLI? {
        var extras: [URL] = []
        if let bundled = Bundle.main.url(forAuxiliaryExecutable: "whisper-cli") {
            extras.append(bundled)
        }
        guard let executable = WhisperExecutable.resolve(extraPaths: extras) else {
            NSLog("whisper.cpp is not installed. Using on-device Apple Speech.")
            return nil
        }
        let directory = directory
        return WhisperCLI(executable: executable) { modelID in
            SpeechModels.isInstalled(modelID, in: directory)
                ? SpeechModels.fileURL(for: modelID, in: directory)
                : nil
        }
    }
}
