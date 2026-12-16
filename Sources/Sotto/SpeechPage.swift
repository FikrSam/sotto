import SwiftUI

/// Pick what turns speech into text: free providers first, then paid.
struct SpeechPage: View {
    @EnvironmentObject var app: AppState
    @ObservedObject private var models = LocalModels.shared
    @AppStorage(Prefs.fallback) private var fallback = true
    var showsHeader = true

    var body: some View {
        VStack(alignment: .leading, spacing: 22) {
            if showsHeader {
                PageHeader("Speech", subtitle: "Choose what turns your voice into text.")
            }

            group("Free", Provider.free)
            group("Paid", Provider.paid)

            if app.provider.needsKey {
                KeyCard(provider: app.provider).id(app.provider)

                Card(padding: 14) {
                    VStack(spacing: 0) {
                        CardRow(title: "Fall back to this Mac",
                                info: "If \(app.provider.name) is offline, out of free quota or the key stops working, Sotto uses Apple's on-device model instead. Free, and works offline.") {
                            Toggle("", isOn: $fallback).labelsHidden().toggleStyle(MonoSwitch())
                        }
                        if fallback && app.onDeviceState != .installed {
                            RowDivider()
                            ModelRow()
                        }
                    }
                    .padding(.horizontal, 10)
                }
            } else {
                Card(padding: 14) {
                    VStack(spacing: 0) {
                        if let model = app.provider.localModel {
                            LocalModelRow(model: model).id(model)
                        } else {
                            ModelRow()
                        }
                        RowDivider()
                        CardRow(title: "Polish on this Mac",
                                info: "Polish (filler words, punctuation, your style) runs on Apple Intelligence's on-device model. Turn Apple Intelligence on in System Settings to use it.") {
                            Text(OnDevicePolish.isAvailable ? "On" : "Needs Apple Intelligence")
                                .font(.app(13))
                                .foregroundStyle(.secondary)
                        }
                    }
                    .padding(.horizontal, 10)
                }
            }
        }
        .task {
            await app.refreshOnDevice()
            models.refresh()
        }
    }

    private func group(_ title: String, _ providers: [Provider]) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            CardLabel(title).padding(.leading, 8)
            LazyVGrid(columns: [GridItem(.adaptive(minimum: 170), spacing: 12)], spacing: 12) {
                ForEach(providers) { p in
                    ProviderTile(provider: p, selected: app.provider == p, status: status(p)) {
                        app.selectProvider(p)
                    }
                }
            }
        }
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

private struct ProviderTile: View {
    let provider: Provider
    let selected: Bool
    let status: String
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            VStack(alignment: .leading, spacing: 0) {
                HStack {
                    Icon(provider.icon, size: 22)
                    Spacer()
                    InfoTip(provider.info)
                }
                Spacer(minLength: 16)
                Text(provider.name)
                    .font(.app(15, .semibold))
                Text(status)
                    .font(.app(12))
                    .opacity(0.65)
                    .padding(.top, 2)
            }
            .padding(14)
            .frame(maxWidth: .infinity, minHeight: 112, alignment: .leading)
            .foregroundStyle(selected ? Color.onBrand : .primary)
            .lifted(fill: selected ? .brand : .card, depth: selected ? 0.8 : 0.6)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .animation(.spring(duration: 0.25), value: selected)
    }
}

/// Apple's speech model: status and the one-time download.
private struct ModelRow: View {
    @EnvironmentObject var app: AppState

    var body: some View {
        HStack(spacing: 12) {
            VStack(alignment: .leading, spacing: 3) {
                InfoLabel("Speech model", info: "Apple's on-device speech model for your language. Downloaded once from Apple and shared with the system. Pick the language on the Style page.")
                    .font(.app(14))
                Text(detail)
                    .font(.app(12))
                    .foregroundStyle(.secondary)
            }
            Spacer()
            switch app.onDeviceState {
            case .missing:
                Button("Download") { app.downloadOnDeviceModel() }.buttonStyle(BrandButtonStyle())
            case .downloading:
                ProgressView().controlSize(.small)
            case .installed:
                Icon("check", size: 20).foregroundStyle(Color.brand)
            case .unsupported:
                EmptyView()
            }
        }
        .frame(minHeight: 54)
    }

    private var detail: String {
        if let error = app.onDeviceError { return error }
        switch app.onDeviceState {
        case .installed: return "Installed. Works offline."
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

    var body: some View {
        VStack(spacing: 0) {
            HStack(spacing: 12) {
                VStack(alignment: .leading, spacing: 3) {
                    InfoLabel("Speech model", info: info)
                        .font(.app(14))
                    Text(detail)
                        .font(.app(12))
                        .foregroundStyle(.secondary)
                }
                Spacer()
                switch models.state(model) {
                case .missing:
                    Button("Download") { models.download(model) }.buttonStyle(BrandButtonStyle())
                case .downloading(let fraction):
                    HStack(spacing: 10) {
                        ProgressView(value: fraction)
                            .progressViewStyle(.linear)
                            .tint(.primary)
                            .frame(width: 110)
                        Button("Cancel") { models.cancel(model) }.buttonStyle(QuietButtonStyle())
                    }
                case .preparing:
                    ProgressView().controlSize(.small)
                case .installed:
                    Button("Remove") { models.remove(model) }.buttonStyle(QuietButtonStyle())
                case .unsupported:
                    EmptyView()
                }
            }
            .frame(minHeight: 54)

            if model == .whisper {
                RowDivider()
                CardRow(title: "Size",
                        info: "Small (217 MB) is quicker on older Macs. Large v3 Turbo (627 MB) is the most accurate. Each size is a separate download.") {
                    MenuPicker(options: WhisperSize.allCases.map { ($0.rawValue, "\($0.title), \($0.megabytes) MB") },
                               selection: $size)
                }
                .onChange(of: size) { _, new in
                    models.setWhisperSize(WhisperSize(rawValue: new) ?? .turbo)
                }
            }
        }
    }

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
        case .installed: return "Installed. Works offline."
        case .downloading(let f): return "Downloading… \(Int(f * 100))% of \(models.size(model)) MB"
        case .preparing: return "Setting up for your Mac. This takes a minute the first time."
        case .missing: return "One-time download, \(models.size(model)) MB."
        case .unsupported: return "Needs a Mac with Apple silicon."
        }
    }
}

/// API key for the selected cloud provider.
private struct KeyCard: View {
    @EnvironmentObject var app: AppState
    let provider: Provider
    @State private var key = ""
    @State private var status: String?
    @State private var checking = false

    var body: some View {
        Card(padding: 18) {
            VStack(alignment: .leading, spacing: 12) {
                HStack {
                    CardLabel("\(provider.name) key",
                              info: "Stored in your Mac's Keychain and sent only to \(provider.name).")
                    Spacer()
                    if let url = provider.keyURL {
                        Link(destination: url) {
                            HStack(spacing: 4) {
                                Text("Get a key")
                                Icon("external", size: 14)
                            }
                            .font(.app(12.5, .medium))
                            .foregroundStyle(Color.secondary)
                        }
                        .tint(.secondary)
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
                    Text(status).font(.app(12)).foregroundStyle(.secondary)
                }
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
                .foregroundStyle(.secondary)
            if let model = app.provider.localModel, LocalModels.shared.state(model) == .missing {
                Button("Download") { LocalModels.shared.download(model) }.buttonStyle(BrandButtonStyle())
            } else if let model = app.provider.localModel, LocalModels.shared.state(model) != .installed {
                ProgressView().controlSize(.small)
            } else if app.provider == .onDevice && app.onDeviceState == .missing {
                Button("Download") { app.downloadOnDeviceModel() }.buttonStyle(BrandButtonStyle())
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
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.app(13, .semibold))
            .padding(.horizontal, 14)
            .padding(.vertical, 6)
            .lifted(Radius.inner, fill: .tile, depth: configuration.isPressed ? 0.1 : 0.3)
            .offset(y: configuration.isPressed ? 0.5 : 0)
    }
}
