import SwiftUI

/// Pick what turns speech into text: free providers first, then paid.
struct SpeechPage: View {
    @EnvironmentObject var app: AppState
    @AppStorage(Prefs.fallback) private var fallback = true

    var body: some View {
        VStack(alignment: .leading, spacing: 22) {
            PageHeader("Speech", subtitle: "Choose what turns your voice into text.")

            group("Free", Provider.free)
            group("Paid", Provider.paid)

            if app.provider.needsKey {
                KeyCard(provider: app.provider).id(app.provider)

                Card(padding: 14) {
                    VStack(spacing: 0) {
                        CardRow(title: "Fall back to this Mac",
                                info: "If \(app.provider.name) is offline, out of free quota or the key stops working, Sotto uses Apple's on-device model instead. Free, and works offline.") {
                            Toggle("", isOn: $fallback).labelsHidden().toggleStyle(.switch)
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
                        ModelRow()
                        RowDivider()
                        CardRow(title: "Polish on this Mac",
                                info: "Polish (filler words, punctuation, your style) runs on Apple Intelligence's on-device model. Turn Apple Intelligence on in System Settings to use it.") {
                            Text(OnDevicePolish.isAvailable ? "On" : "Needs Apple Intelligence")
                                .font(.system(size: 13))
                                .foregroundStyle(.secondary)
                        }
                    }
                    .padding(.horizontal, 10)
                }
            }
        }
        .task { await app.refreshOnDevice() }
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
                    .font(.system(size: 15, weight: .semibold))
                Text(status)
                    .font(.system(size: 12))
                    .opacity(0.65)
                    .padding(.top, 2)
            }
            .padding(14)
            .frame(maxWidth: .infinity, minHeight: 112, alignment: .leading)
            .foregroundStyle(selected ? Color.onBrand : .primary)
            .background(RoundedRectangle(cornerRadius: Radius.container)
                .fill(selected ? Color.brand : Color.card))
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
                    .font(.system(size: 14))
                Text(detail)
                    .font(.system(size: 12))
                    .foregroundStyle(.secondary)
            }
            Spacer()
            switch app.onDeviceState {
            case .missing:
                Button("Download") { app.downloadOnDeviceModel() }.buttonStyle(BrandButtonStyle())
            case .downloading:
                ProgressView().controlSize(.small)
            case .installed:
                Icon("check-circle", size: 20).foregroundStyle(Color.brand)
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
                                Icon("square-arrow-right-up", size: 14)
                            }
                            .font(.system(size: 12.5, weight: .medium))
                            .foregroundStyle(Color.secondary)
                        }
                        .tint(.secondary)
                    }
                }
                HStack(spacing: 10) {
                    SecureField(app.hasKey(provider) ? "Saved. Paste a new key to replace it." : provider.keyPlaceholder,
                                text: $key)
                        .textFieldStyle(.plain)
                        .font(.system(size: 14))
                        .padding(.horizontal, 14)
                        .frame(height: 38)
                        .background(RoundedRectangle(cornerRadius: Radius.inner).fill(Color.raised))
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
                    Text(status).font(.system(size: 12)).foregroundStyle(.secondary)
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
                .font(.system(size: 13))
                .foregroundStyle(.secondary)
            if app.provider == .onDevice && app.onDeviceState == .missing {
                Button("Download") { app.downloadOnDeviceModel() }.buttonStyle(BrandButtonStyle())
            } else if app.provider == .onDevice && app.onDeviceState == .downloading {
                ProgressView().controlSize(.small)
            } else {
                Button(app.provider.needsKey ? "Add key" : "Choose") {
                    WindowModel.shared.page = .speech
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
            .font(.system(size: 13, weight: .semibold))
            .padding(.horizontal, 14)
            .padding(.vertical, 6)
            .background(RoundedRectangle(cornerRadius: Radius.inner).fill(Color.raised))
            .opacity(configuration.isPressed ? 0.7 : 1)
    }
}
