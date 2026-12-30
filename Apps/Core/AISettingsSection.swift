import SwiftUI
import TLAI
import TLModel

/// The Core window: the short placeholder, then the AI settings.
struct CoreRootView: View {
    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 28) {
                VStack(alignment: .leading, spacing: 8) {
                    Text(String(localized: "app.name"))
                        .font(.largeTitle)
                    Text(String(localized: "placeholder.body"))
                        .frame(maxWidth: .infinity, alignment: .leading)
                }
                AISettingsSection()
            }
            .padding(24)
            .frame(maxWidth: .infinity, alignment: .topLeading)
        }
        .frame(minWidth: 560, minHeight: 480)
    }
}

/// Providers and models. The cloud key is saved in the Keychain, not in these settings.
struct AISettingsSection: View {
    @State private var settings: AISettings
    @State private var lmStudioAddress: String
    @State private var cloudAddress: String
    @State private var apiKeyDraft = ""
    @State private var keyIsSaved = false
    @State private var keyStatus = ""
    @State private var addressStatus = ""
    @State private var modelStatus = ""
    @State private var lmStudioModels: [String] = []

    private let keyStore = KeychainAPIKeyStore()

    init() {
        let loaded = AISettingsDisk.load(
            from: .standard,
            physicalBytes: ProcessInfo.processInfo.physicalMemory
        )
        _settings = State(initialValue: loaded)
        _lmStudioAddress = State(initialValue: loaded.lmStudioBaseURL.absoluteString)
        _cloudAddress = State(initialValue: loaded.cloudBaseURL.absoluteString)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            Text(String(localized: "ai.section.title"))
                .font(.title2)
            Text(memoryNote)
                .foregroundStyle(.secondary)
            Text(String(localized: "ai.section.footer"))
                .font(.callout)

            TextField(String(localized: "ai.lmStudio.address"), text: $lmStudioAddress)
                .textFieldStyle(.roundedBorder)
                .accessibilityLabel(String(localized: "ai.lmStudio.address"))
                .onSubmit { commitAddress(lmStudioAddress, into: \.lmStudioBaseURL, reportErrors: true) }
                .onChange(of: lmStudioAddress) { _, newValue in
                    commitAddress(newValue, into: \.lmStudioBaseURL, reportErrors: false)
                }
            TextField(String(localized: "ai.cloud.address"), text: $cloudAddress)
                .textFieldStyle(.roundedBorder)
                .accessibilityLabel(String(localized: "ai.cloud.address"))
                .onSubmit { commitAddress(cloudAddress, into: \.cloudBaseURL, reportErrors: true) }
                .onChange(of: cloudAddress) { _, newValue in
                    commitAddress(newValue, into: \.cloudBaseURL, reportErrors: false)
                }
            if !addressStatus.isEmpty {
                Text(addressStatus)
                    .font(.callout)
                    .foregroundStyle(.secondary)
            }

            Toggle(String(localized: "ai.fallback"), isOn: cloudFallback)
                .accessibilityLabel(String(localized: "ai.fallback"))
            keyRow

            Button(String(localized: "ai.refreshModels")) {
                Task { await refreshModels() }
            }
            if !modelStatus.isEmpty {
                Text(modelStatus)
                    .font(.callout)
                    .foregroundStyle(.secondary)
            }

            ForEach(AITaskKind.allCases, id: \.self) { task in
                Text(taskTitle(task))
                    .font(.title3)
                    .padding(.top, 4)
                ForEach(Language.allCases, id: \.rawValue) { language in
                    ModelChoiceRow(
                        taskTitle: taskTitle(task),
                        languageTitle: languageName(language),
                        selection: selectionBinding(task: task, language: language),
                        lmStudioModels: lmStudioModels
                    )
                }
            }
        }
        .onAppear(perform: refreshKeyStatus)
    }

    private var cloudFallback: Binding<Bool> {
        Binding(
            get: { settings.allowCloudWhenLocalIsDown },
            set: { newValue in
                settings.allowCloudWhenLocalIsDown = newValue
                persist()
            }
        )
    }

    private var keyRow: some View {
        VStack(alignment: .leading, spacing: 8) {
            SecureField(String(localized: "ai.cloud.key"), text: $apiKeyDraft)
                .textFieldStyle(.roundedBorder)
                .accessibilityLabel(String(localized: "ai.cloud.key"))
            HStack {
                Button(String(localized: "ai.cloud.saveKey"), action: saveKey)
                    .disabled(apiKeyDraft.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                    .accessibilityLabel(String(localized: "ai.cloud.saveKey"))
                if keyIsSaved {
                    Button(String(localized: "ai.cloud.removeKey"), action: removeKey)
                        .accessibilityLabel(String(localized: "ai.cloud.removeKey"))
                }
            }
            if !keyStatus.isEmpty {
                Text(keyStatus)
                    .font(.callout)
                    .foregroundStyle(.secondary)
            }
        }
    }

    private var memoryNote: String {
        switch MacMemoryClass.classify(physicalBytes: ProcessInfo.processInfo.physicalMemory) {
        case .eightGB:
            return String(localized: "ai.memory.eight")
        case .sixteenGB:
            return String(localized: "ai.memory.sixteen")
        }
    }

    private func selectionBinding(task: AITaskKind, language: Language) -> Binding<ModelSelection> {
        Binding(
            get: { settings.selection(for: task, language: language) },
            set: { newValue in
                settings.setSelection(newValue, for: task, language: language)
                persist()
            }
        )
    }

    private func persist() {
        do {
            try AISettingsDisk.save(settings, to: .standard)
        } catch {
            addressStatus = String(localized: "ai.saveFailed")
        }
    }

    private func commitAddress(
        _ raw: String,
        into keyPath: WritableKeyPath<AISettings, URL>,
        reportErrors: Bool
    ) {
        guard let url = httpURL(from: raw) else {
            if reportErrors {
                addressStatus = String(localized: "ai.invalidAddress")
            }
            return
        }
        guard settings[keyPath: keyPath] != url else {
            if reportErrors {
                addressStatus = ""
            }
            return
        }
        settings[keyPath: keyPath] = url
        addressStatus = ""
        persist()
    }

    private func httpURL(from raw: String) -> URL? {
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard let url = URL(string: trimmed),
              let scheme = url.scheme?.lowercased(),
              scheme == "http" || scheme == "https",
              url.host != nil
        else {
            return nil
        }
        return url
    }

    private func refreshModels() async {
        guard httpURL(from: lmStudioAddress) != nil, httpURL(from: cloudAddress) != nil else {
            addressStatus = String(localized: "ai.invalidAddress")
            return
        }
        commitAddress(lmStudioAddress, into: \.lmStudioBaseURL, reportErrors: false)
        commitAddress(cloudAddress, into: \.cloudBaseURL, reportErrors: false)
        let provider = LMStudioProvider(baseURL: settings.lmStudioBaseURL)
        do {
            let found = try await provider.listModels()
            lmStudioModels = found.map(\.id)
            modelStatus = found.isEmpty
                ? String(localized: "ai.models.empty")
                : String(localized: "ai.models.loaded")
        } catch {
            modelStatus = String(localized: "ai.models.failed")
        }
    }

    private func saveKey() {
        let trimmed = apiKeyDraft.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }
        do {
            try keyStore.save(trimmed, account: APIKeyAccount.cloud)
            apiKeyDraft = ""
            keyIsSaved = true
            keyStatus = String(localized: "ai.cloud.keySaved")
        } catch {
            keyStatus = String(localized: "ai.cloud.keyFailed")
        }
    }

    private func removeKey() {
        do {
            try keyStore.delete(account: APIKeyAccount.cloud)
            keyIsSaved = false
            keyStatus = ""
        } catch {
            keyStatus = String(localized: "ai.cloud.keyFailed")
        }
    }

    private func refreshKeyStatus() {
        let saved = (try? keyStore.load(account: APIKeyAccount.cloud))?
            .trimmingCharacters(in: .whitespacesAndNewlines)
        keyIsSaved = !(saved ?? "").isEmpty
        if keyIsSaved {
            keyStatus = String(localized: "ai.cloud.keySaved")
        }
    }

    private func taskTitle(_ task: AITaskKind) -> String {
        switch task {
        case .extraction:
            return String(localized: "ai.task.extraction")
        case .embedding:
            return String(localized: "ai.task.embedding")
        case .chat:
            return String(localized: "ai.task.chat")
        }
    }

    private func languageName(_ language: Language) -> String {
        switch language {
        case .english:
            return String(localized: "ai.language.en")
        case .russian:
            return String(localized: "ai.language.ru")
        case .hebrew:
            return String(localized: "ai.language.he")
        }
    }
}

private struct ModelChoiceRow: View {
    var taskTitle: String
    var languageTitle: String
    @Binding var selection: ModelSelection
    var lmStudioModels: [String]

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(languageTitle)
            Picker(String(localized: "ai.provider.picker"), selection: $selection.provider) {
                Text(String(localized: "ai.provider.local")).tag(AIProviderKind.lmStudio)
                Text(String(localized: "ai.provider.cloud")).tag(AIProviderKind.cloud)
            }
            .pickerStyle(.menu)
            modelControl
        }
        .padding(.bottom, 4)
    }

    @ViewBuilder
    private var modelControl: some View {
        if selection.provider == .lmStudio && !lmStudioModels.isEmpty {
            Picker(String(localized: "ai.model.local"), selection: $selection.localModelID) {
                ForEach(localChoices, id: \.self) { id in
                    Text(id).tag(id)
                }
            }
            .pickerStyle(.menu)
            .accessibilityLabel(modelLabel("ai.model.local"))
        } else if selection.provider == .lmStudio {
            TextField(String(localized: "ai.model.local"), text: $selection.localModelID)
                .textFieldStyle(.roundedBorder)
                .accessibilityLabel(modelLabel("ai.model.local"))
        } else {
            TextField(String(localized: "ai.model.cloud"), text: $selection.cloudModelID)
                .textFieldStyle(.roundedBorder)
                .accessibilityLabel(modelLabel("ai.model.cloud"))
        }
    }

    /// VoiceOver hears which task and language this model belongs to.
    private func modelLabel(_ key: String.LocalizationValue) -> String {
        "\(taskTitle), \(languageTitle), \(String(localized: key))"
    }

    private var localChoices: [String] {
        var ids = lmStudioModels
        if !ids.contains(selection.localModelID) {
            ids.insert(selection.localModelID, at: 0)
        }
        return ids
    }
}
