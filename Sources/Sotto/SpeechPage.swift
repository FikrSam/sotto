import SwiftUI

/// What turns speech into text: the engine you use, then every other one,
/// folded away until you want to compare.
struct SpeechPage: View {
    @EnvironmentObject var app: AppState
    @ObservedObject private var models = LocalModels.shared
    @AppStorage(Prefs.fallback) private var fallback = true
    @State private var showAll: Bool
    private let showsHeader: Bool

    init(showsHeader: Bool = true, showAll: Bool = false) {
        self.showsHeader = showsHeader
        _showAll = State(initialValue: showAll)
    }

    private var recommended: Provider { .recommended(languages: app.languages) }

    var body: some View {
        VStack(alignment: .leading, spacing: 36) {
            if showsHeader {
                PageHeader("Speech")
            }

            VStack(spacing: 12) {
                CurrentEngine(provider: app.provider, recommended: app.provider == recommended, ready: ready(app.provider),
                              status: status(app.provider))
                if app.provider != recommended { suggestion }
            }

            if app.provider.needsKey {
                KeyEntry(provider: app.provider).id(app.provider)
            } else if !OnDevicePolish.isAvailable {
                ListBox { polish }
            }

            VStack(alignment: .leading, spacing: 28) {
                Button { withAnimation(.smooth(duration: 0.3)) { showAll.toggle() } } label: {
                    HStack(spacing: 8) {
                        Text("All engines").font(.app(16, .semibold))
                        Icon("more", size: 14).foregroundStyle(Color.soft).rotationEffect(.degrees(showAll ? 180 : 0))
                    }
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityValue(showAll ? "Shown" : "Hidden")

                if showAll {
                    VStack(alignment: .leading, spacing: 28) {
                        group("On this Mac", Provider.onThisMac)
                        group("Free with a key", Provider.freeWithKey)
                        group("Paid", Provider.paid)
                        PageSection("Options") { ListBox { options } }
                    }
                    .transition(.opacity)
                }
            }
        }
        .task {
            await app.refreshOnDevice()
            models.refresh()
        }
    }

    /// Only when another engine would suit this Mac and your languages better.
    private var suggestion: some View {
        HStack(spacing: 12) {
            Icon(recommended.icon, size: 20)
            InfoLabel("\(recommended.name) is recommended for you", info: recommended.info).font(.app(14))
            Spacer()
            Button("Use it") { app.selectProvider(recommended) }.buttonStyle(QuietButtonStyle())
        }
        .padding(.horizontal, 20)
        .frame(minHeight: 60)
        .lifted()
    }

    @ViewBuilder private var options: some View {
        if app.provider.needsKey {
            ControlRow(title: "Fall back to this Mac",
                       info: "If \(app.provider.name) is offline, out of free quota or the key stops working, Sotto uses Apple's on-device model instead. Free, and works offline.") {
                Toggle("", isOn: $fallback).labelsHidden().toggleStyle(MonoSwitch())
            }
            if fallback && app.onDeviceState != .installed { ModelRow() }
        } else {
            if let model = app.provider.localModel {
                LocalModelRow(model: model).id(model)
            } else {
                ModelRow()
            }
            if OnDevicePolish.isAvailable { polish }
        }
    }

    private var polish: some View {
        ControlRow(title: "Polish on this Mac",
                   info: "Polish (filler words, punctuation, your style) runs on Apple Intelligence's on-device model. Turn Apple Intelligence on in System Settings to use it.") {
            if OnDevicePolish.isAvailable {
                Icon("check", size: 18).foregroundStyle(Color.accent)
                    .accessibilityHidden(false).accessibilityLabel("On")
            } else {
                Text("Needs Apple Intelligence").font(.app(13)).foregroundStyle(Color.soft)
            }
        }
    }

    private func group(_ title: String, _ providers: [Provider]) -> some View {
        PageSection(title) {
            LazyVGrid(columns: StylePage.columns(3), spacing: 12) {
                ForEach(providers) { p in
                    ProviderTile(provider: p, selected: app.provider == p, status: status(p), ready: ready(p)) {
                        app.selectProvider(p)
                    }
                }
            }
        }
    }

    private func ready(_ p: Provider) -> Bool {
        if let model = p.localModel { return models.state(model) == .installed }
        return p == .onDevice ? app.onDeviceState == .installed : app.hasKey(p)
    }

    private func status(_ p: Provider) -> String {
        if let model = p.localModel {
            switch models.state(model) {
            case .installed: return "Ready"
            case .downloading(let f): return "Downloading \(Int(f * 100))%"
            case .preparing: return "Setting up…"
            case .missing: return "\(models.size(model)) MB download"
            case .unsupported: return "Needs Apple silicon"
            }
        }
        if p == .onDevice {
            switch app.onDeviceState {
            case .installed: return "Ready"
            case .downloading: return "Downloading…"
            case .missing: return "One-time download"
            case .unsupported: return "Not available on this Mac"
            }
        }
        return app.hasKey(p) ? "Key saved" : p.tagline
    }
}

/// The engine in use, large, with the one thing it may still need from you.
private struct CurrentEngine: View {
    @EnvironmentObject var app: AppState
    @ObservedObject private var models = LocalModels.shared
    let provider: Provider
    let recommended: Bool
    let ready: Bool
    let status: String

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(alignment: .top) {
                Icon(provider.icon, size: 34, filled: true).foregroundStyle(Color.accent)
                Spacer()
                action
            }
            Spacer(minLength: 28)
            HStack(spacing: 8) {
                Text(provider.name).font(.app(24, .semibold))
                InfoTip(provider.info)
            }
            if let error {
                Text(error).font(.app(13)).padding(.top, 6)
            } else {
                HStack(spacing: 18) {
                    ForEach(facts, id: \.text) { fact in
                        HStack(spacing: 6) {
                            Icon(fact.icon, size: 15)
                            Text(fact.text).font(.app(13))
                        }
                    }
                }
                .padding(.top, 8)
            }
        }
        .padding(22)
        .frame(maxWidth: .infinity, minHeight: 168, alignment: .leading)
        .lifted()
        .animation(.smooth(duration: 0.25), value: provider)
    }

    private var facts: [(icon: String, text: String)] {
        guard ready || provider.needsKey else { return [("download", status)] }
        var facts = provider.needsKey
            ? [("cloud", "Online"), ("key", ready ? "Key saved" : "Needs a key")]
            : [("laptop", "Stays on this Mac"), ("check", "Free")]
        if recommended { facts.append(("sparkle", "Recommended")) }
        return facts
    }

    private var error: String? {
        provider.localModel.map { models.errors[$0] } ?? (provider == .onDevice ? app.onDeviceError : nil)
    }

    @ViewBuilder private var action: some View {
        if ready {
            Icon("check", size: 20).foregroundStyle(Color.accent)
                .accessibilityHidden(false).accessibilityLabel("Ready")
        } else if let model = provider.localModel {
            switch models.state(model) {
            case .missing:
                IconButton("download", "Download \(models.size(model)) MB", kind: .main) { models.download(model) }
            case .downloading(let fraction):
                HStack(spacing: 10) {
                    ProgressView(value: fraction).progressViewStyle(.linear).tint(Color.accent).frame(width: 110)
                    IconButton("close", "Cancel download") { models.cancel(model) }
                }
            case .preparing: ProgressView().controlSize(.small)
            case .installed, .unsupported: EmptyView()
            }
        } else if provider == .onDevice {
            switch app.onDeviceState {
            case .missing: IconButton("download", "Download", kind: .main) { app.downloadOnDeviceModel() }
            case .downloading: ProgressView().controlSize(.small)
            case .installed, .unsupported: EmptyView()
            }
        }
    }
}

private struct ProviderTile: View {
    let provider: Provider
    let selected: Bool
    let status: String
    let ready: Bool
    let action: () -> Void
    @State private var hover = false

    var body: some View {
        Button(action: action) {
            VStack(alignment: .leading, spacing: 0) {
                HStack {
                    Icon(provider.icon, size: 22, filled: selected).foregroundStyle(selected ? Color.accent : Color.text)
                    Spacer()
                    InfoTip(provider.info).opacity(hover ? 1 : 0)
                    if ready {
                        Icon(provider.needsKey ? "key" : "check", size: 16).foregroundStyle(Color.accent)
                    }
                }
                Spacer(minLength: 16)
                Text(provider.name)
                    .font(.app(16, .semibold))
                if !ready {
                    Text(status)
                        .font(.app(12))
                        .foregroundStyle(selected ? Color.text : Color.soft)
                        .padding(.top, 2)
                }
            }
            .padding(14)
            .frame(maxWidth: .infinity, minHeight: 112, alignment: .leading)
            .choice(selected: selected, fill: .card)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .onHover { hover = $0 }
        .accessibilityLabel("\(provider.name), \(status)")
        .accessibilityHint(provider.info)
        .animation(.spring(duration: 0.25), value: selected)
    }
}

/// Apple's speech model: status and the one-time download.
private struct ModelRow: View {
    @EnvironmentObject var app: AppState

    var body: some View {
        HStack(spacing: 12) {
            VStack(alignment: .leading, spacing: 3) {
                InfoLabel("Speech model", info: "Apple's on-device speech model for your language. Downloaded once from Apple and shared with the system. Pick the language in General settings.")
                    .font(.app(14))
                Text(detail)
                    .font(.app(12))
                    .foregroundStyle(Color.soft)
            }
            Spacer()
            switch app.onDeviceState {
            case .missing:
                IconButton("download", "Download", kind: .main) { app.downloadOnDeviceModel() }
            case .downloading:
                ProgressView().controlSize(.small)
            case .installed:
                Icon("check", size: 20).foregroundStyle(Color.accent)
            case .unsupported:
                EmptyView()
            }
        }
        .frame(minHeight: 60)
    }

    private var detail: String {
        if let error = app.onDeviceError { return error }
        switch app.onDeviceState {
        case .installed: return "Works offline"
        case .downloading: return "Downloading…"
        case .missing: return "Needs a one-time download from Apple."
        case .unsupported:
            return OnDevice.isSupported ? "Not available for this language." : "Needs macOS 26 or later."
        }
    }
}

/// A downloadable model: get it, watch it download, choose a size, remove it.
private struct LocalModelRow: View {
    @ObservedObject private var models = LocalModels.shared
    @AppStorage(Prefs.whisperSize) private var size = WhisperSize.turbo.rawValue
    let model: LocalModel
    @State private var confirmRemove = false

    var body: some View {
        VStack(spacing: 0) {
            HStack(spacing: 12) {
                VStack(alignment: .leading, spacing: 3) {
                    InfoLabel("Speech model", info: info)
                        .font(.app(14))
                    Text(detail)
                        .font(.app(12))
                        .foregroundStyle(Color.soft)
                }
                Spacer()
                switch models.state(model) {
                case .missing:
                    IconButton("download", "Download", kind: .main) { models.download(model) }
                case .downloading(let fraction):
                    HStack(spacing: 10) {
                        ProgressView(value: fraction)
                            .progressViewStyle(.linear)
                            .tint(Color.accent)
                            .frame(width: 110)
                        IconButton("close", "Cancel download") { models.cancel(model) }
                    }
                case .preparing:
                    ProgressView().controlSize(.small)
                case .installed:
                    IconButton("trash", "Remove model", kind: .quiet) { confirmRemove = true }
                case .unsupported:
                    EmptyView()
                }
            }
            .frame(minHeight: 60)

            if model == .whisper {
                ControlRow(title: "Size",
                        info: "Small (217 MB) is quicker on older Macs. Large v3 Turbo (627 MB) is the most accurate. Each size is a separate download.") {
                    MenuPicker(options: WhisperSize.allCases.map { ($0.rawValue, "\($0.title), \($0.megabytes) MB") },
                               selection: $size)
                }
                .onChange(of: size) { _, new in
                    models.setWhisperSize(WhisperSize(rawValue: new) ?? .turbo)
                }
            }
        }
        .confirmationDialog(removeTitle, isPresented: $confirmRemove) {
            Button("Remove", role: .destructive) { models.remove(model) }
        } message: {
            Text("Using it again means downloading \(models.size(model)) MB.")
        }
    }

    // An icon is easier to hit by accident than a word, so removing asks first.
    private var removeTitle: String { "Remove \(model == .parakeet ? "Parakeet" : "Whisper")?" }

    private var info: String {
        switch model {
        case .parakeet:
            return "Parakeet TDT v3 by NVIDIA (CC-BY-4.0), run with FluidAudio. Downloaded once from Hugging Face, then it never leaves your Mac and works offline."
        case .whisper:
            return "Whisper by OpenAI (MIT), run with WhisperKit by Argmax. Downloaded once from Hugging Face, then it never leaves your Mac and works offline."
        }
    }

    private var detail: String {
        if let error = models.errors[model] { return error }
        switch models.state(model) {
        case .installed: return "Works offline"
        case .downloading(let f): return "Downloading… \(Int(f * 100))% of \(models.size(model)) MB"
        case .preparing: return "Setting up for your Mac. This takes a minute the first time."
        case .missing: return "One-time download, \(models.size(model)) MB."
        case .unsupported: return "Needs a Mac with Apple silicon."
        }
    }
}

/// API key for the selected cloud provider.
private struct KeyEntry: View {
    @EnvironmentObject var app: AppState
    let provider: Provider
    @State private var key = ""
    @State private var status: String?
    @State private var checking = false

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                InfoLabel("\(provider.name) key",
                          info: "Stored in your Mac's Keychain and sent only to \(provider.name).")
                    .font(.app(16, .semibold))
                Spacer()
                if let url = provider.keyURL {
                    Link(destination: url) {
                        HStack(spacing: 4) {
                            Text("Get a key")
                            Icon("external", size: 14)
                        }
                        .font(.app(12, .medium))
                        .foregroundStyle(Color.soft)
                    }
                    .tint(Color.soft)
                }
            }
            HStack(spacing: 10) {
                SecureField(app.hasKey(provider) ? "Saved. Paste a new key to replace it." : provider.keyPlaceholder,
                            text: $key)
                    .textFieldStyle(.plain)
                    .font(.app(14))
                    .padding(.horizontal, 14)
                    .frame(height: 38)
                    .sunken()
                    .onSubmit(save)
                if !key.isEmpty {
                    Button("Save", action: save).buttonStyle(BrandButtonStyle())
                } else if app.hasKey(provider) {
                    Button(checking ? "Checking…" : "Test", action: test)
                        .buttonStyle(QuietButtonStyle())
                        .disabled(checking)
                }
            }
            if let status {
                Text(status).font(.app(12)).foregroundStyle(Color.soft)
            }
        }
    }

    private func save() {
        guard !key.isEmpty else { return }
        app.setKey(key, for: provider)
        key = ""
        test()
    }

    private func test() {
        checking = true
        status = nil
        Task {
            let error = await app.verifyKey(for: provider)
            status = error.map { "Didn't work: \($0)" } ?? "Key works."
            checking = false
        }
    }
}

/// What the Setup page offers for the engine step.
struct EngineStepAction: View {
    @EnvironmentObject var app: AppState

    var body: some View {
        HStack(spacing: 10) {
            Text(app.provider.name)
                .font(.app(13))
                .foregroundStyle(Color.soft)
            if let model = app.provider.localModel, LocalModels.shared.state(model) == .missing {
                IconButton("download", "Download", kind: .main) { LocalModels.shared.download(model) }
            } else if let model = app.provider.localModel, LocalModels.shared.state(model) != .installed {
                ProgressView().controlSize(.small)
            } else if app.provider == .onDevice && app.onDeviceState == .missing {
                IconButton("download", "Download", kind: .main) { app.downloadOnDeviceModel() }
            } else if app.provider == .onDevice && app.onDeviceState == .downloading {
                ProgressView().controlSize(.small)
            } else {
                Button(app.provider.needsKey ? "Add key" : "Choose") {
                    WindowModel.shared.settingsSection = .speech
                    WindowModel.shared.showSettings = true
                }
                .buttonStyle(BrandButtonStyle())
            }
        }
    }
}

/// Soft filled button for secondary actions.
struct QuietButtonStyle: ButtonStyle {
    @Environment(\.isEnabled) private var isEnabled

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.app(13, .semibold))
            .padding(.horizontal, 14)
            .padding(.vertical, 6)
            .lifted(Radius.inner, fill: .tile, shadow: .clear)
            .opacity(configuration.isPressed ? 0.75 : (isEnabled ? 1 : 0.4))
            .offset(y: configuration.isPressed ? 0.5 : 0)
    }
}
