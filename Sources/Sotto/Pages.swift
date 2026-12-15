import AppKit
import SwiftUI

// MARK: - Today (dashboard)

struct DashboardPage: View {
    @EnvironmentObject var app: AppState
    @ObservedObject private var model = WindowModel.shared
    @Binding var page: Page

    var body: some View {
        let s = app.stats
        let days = s.recentWords(30)
        VStack(alignment: .leading, spacing: 18) {
            greeting
                .padding(.top, model.collapsed ? 64 : 62)
                .padding(.bottom, 10)

            VoiceCard(days: days, words: days.reduce(0, +), dictations: s.recentCount(30))

            Card(padding: 0) {
                HStack(spacing: 0) {
                    StatCell(value: "\(s.wpm)", unit: "wpm", label: "Speaking speed",
                             info: "How fast you talk on average. Most people type about 40 wpm.")
                    divider
                    StatCell(value: "\(s.minutesSaved)", unit: "min", label: "Time saved",
                             info: "Time you'd have spent typing the same words at 40 wpm, minus the time spent talking.")
                    divider
                    StatCell(value: "\(s.streak)", unit: s.streak == 1 ? "day" : "days", label: "Streak",
                             info: "Days in a row you've dictated something.")
                }
                .fixedSize(horizontal: false, vertical: true)
            }

            LastSaidCard(item: app.history.first)
        }
    }

    private var divider: some View {
        Rectangle().fill(Color.line).frame(width: 1).padding(.vertical, 20)
    }

    private var greeting: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(Self.salutation())
                .font(.system(size: 32, weight: .semibold))
            if app.isReady {
                HStack(spacing: 6) {
                    Text("Hold")
                    Keycap(label: app.talkKey.label, size: 12)
                    Text("anywhere to talk.")
                }
                .font(.system(size: 14))
                .foregroundStyle(.secondary)
            } else {
                HStack(spacing: 10) {
                    Text("A couple of things to set up first.")
                        .font(.system(size: 14))
                        .foregroundStyle(.secondary)
                    Button("Finish setup") { page = .setup }
                        .buttonStyle(BrandButtonStyle())
                }
            }
        }
    }

    private static func salutation() -> String {
        switch Calendar.current.component(.hour, from: Date()) {
        case 5..<12: return "Good morning"
        case 12..<17: return "Good afternoon"
        case 17..<22: return "Good evening"
        default: return "Hello, night owl"
        }
    }
}

/// The hero: the last 30 days drawn like the logo, ending in a full stop.
private struct VoiceCard: View {
    let days: [Int]
    let words: Int
    let dictations: Int

    var body: some View {
        Card(padding: 26) {
            VStack(alignment: .leading, spacing: 20) {
                VStack(alignment: .leading, spacing: 6) {
                    CardLabel("Last 30 days", info: "Each bar is a day, taller for more words. Today is the full stop at the end.")
                    HStack(alignment: .firstTextBaseline, spacing: 8) {
                        Text(words.formatted())
                            .font(.system(size: 54, weight: .medium))
                            .monospacedDigit()
                            .contentTransition(.numericText())
                        Text(words == 1 ? "word" : "words")
                            .font(.system(size: 20))
                            .foregroundStyle(.secondary)
                    }
                    Text(caption)
                        .font(.system(size: 13))
                        .foregroundStyle(.secondary)
                }
                VoiceBars(values: days)
                    .frame(height: 112)
                HStack {
                    Text("30 days ago")
                    Spacer()
                    Text("Today")
                }
                .font(.system(size: 11.5))
                .foregroundStyle(.tertiary)
            }
        }
    }

    private var caption: String {
        guard words > 0 else { return "Your first words will start the line." }
        let pages = Double(words) / 300
        let pageText = pages < 1 ? "Less than a page" : "About \(Int(pages.rounded())) \(pages.rounded() == 1 ? "page" : "pages")"
        return "\(pageText) · \(dictations) \(dictations == 1 ? "dictation" : "dictations")"
    }
}

private struct VoiceBars: View {
    let values: [Int]
    @State private var grown = false

    var body: some View {
        GeometryReader { geo in
            let slot = geo.size.width / CGFloat(values.count + 1)
            let bar = min(14, max(4, slot * 0.55))
            let most = max(1, values.max() ?? 1)
            HStack(spacing: 0) {
                ForEach(values.indices, id: \.self) { i in
                    let v = values[i]
                    let full = v == 0 ? bar : max(bar, CGFloat(v) / CGFloat(most) * geo.size.height)
                    Capsule()
                        .fill(LinearGradient(colors: [Color.brand, Color.brand.opacity(0.8)],
                                             startPoint: .top, endPoint: .bottom))
                        .opacity(v == 0 ? 0.16 : (i == values.count - 1 ? 1 : 0.8))
                        .shadow(color: Color.lift, radius: 0.6, y: 0.8)
                        .frame(width: bar, height: grown ? full : bar)
                        .frame(width: slot, height: geo.size.height)
                        .help(tooltip(i, v))
                        .animation(.spring(duration: 0.6, bounce: 0.2).delay(Double(i) * 0.012), value: grown)
                }
                // The full stop.
                Circle()
                    .fill(Color.brand)
                    .frame(width: bar, height: bar)
                    .frame(width: slot, height: geo.size.height)
            }
        }
        .onAppear { grown = true }
    }

    private func tooltip(_ i: Int, _ words: Int) -> String {
        let date = Calendar.current.date(byAdding: .day, value: i - (values.count - 1), to: Date())!
        return "\(date.formatted(.dateTime.weekday(.wide).month().day())) · \(words) words"
    }
}

private struct StatCell: View {
    let value: String
    let unit: String
    let label: String
    let info: String

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            CardLabel(label, info: info)
            HStack(alignment: .firstTextBaseline, spacing: 5) {
                Text(value)
                    .font(.system(size: 34, weight: .medium))
                    .monospacedDigit()
                    .contentTransition(.numericText())
                Text(unit)
                    .font(.system(size: 14))
                    .foregroundStyle(.secondary)
            }
        }
        .padding(.horizontal, 24)
        .padding(.vertical, 22)
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

private struct LastSaidCard: View {
    let item: HistoryItem?

    var body: some View {
        Card(padding: 26) {
            VStack(alignment: .leading, spacing: 14) {
                HStack {
                    CardLabel("Last thing you said")
                    Spacer()
                    if let item { CopyButton(text: item.text) }
                }
                if let item {
                    Text("“\(item.text)”")
                        .font(.system(size: 19))
                        .lineSpacing(5)
                        .lineLimit(5)
                        .textSelection(.enabled)
                    Text("\(item.date.formatted(.relative(presentation: .named))) · \(item.words) words")
                        .font(.system(size: 12.5))
                        .foregroundStyle(.tertiary)
                } else {
                    Text("Your words will show up here.")
                        .font(.system(size: 19))
                        .foregroundStyle(.tertiary)
                }
            }
        }
    }
}

struct CopyButton: View {
    let text: String
    @State private var copied = false

    var body: some View {
        Button {
            Paster.copy(text)
            copied = true
            DispatchQueue.main.asyncAfter(deadline: .now() + 1.2) { copied = false }
        } label: {
            HStack(spacing: 5) {
                Icon(copied ? "check" : "copy", size: 14)
                Text(copied ? "Copied" : "Copy")
            }
            .font(.system(size: 12, weight: .medium))
            .foregroundStyle(.secondary)
        }
        .buttonStyle(.plain)
    }
}

/// Filled ink/cream button.
struct BrandButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.system(size: 13, weight: .semibold))
            .foregroundStyle(Color.onBrand)
            .padding(.horizontal, 14)
            .padding(.vertical, 6)
            .lifted(Radius.inner, fill: .brand, depth: configuration.isPressed ? 0.1 : 0.35)
            .offset(y: configuration.isPressed ? 0.5 : 0)
    }
}

// MARK: - History

struct HistoryPage: View {
    @EnvironmentObject var app: AppState
    @State private var query = ""

    private var items: [HistoryItem] {
        let q = query.trimmingCharacters(in: .whitespaces)
        return q.isEmpty ? app.history : app.history.filter { $0.text.localizedCaseInsensitiveContains(q) }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 18) {
            PageHeader("History", subtitle: "Everything you've said, kept on this Mac.") {
                HStack(spacing: 6) {
                    Icon("search", size: 14).foregroundStyle(.secondary)
                    TextField("Search", text: $query).textFieldStyle(.plain)
                }
                .padding(.horizontal, 12)
                .frame(width: 220, height: 32)
                .sunken()
            }

            Card(padding: 10) {
                if items.isEmpty {
                    Text(app.history.isEmpty ? "Nothing yet." : "No matches.")
                        .font(.system(size: 17))
                        .foregroundStyle(.tertiary)
                        .frame(maxWidth: .infinity, minHeight: 140)
                } else {
                    LazyVStack(spacing: 0) {
                        ForEach(items.prefix(300)) { item in
                            HistoryRow(item: item)
                            if item.id != items.prefix(300).last?.id {
                                RowDivider().padding(.horizontal, 14)
                            }
                        }
                    }
                }
            }
        }
    }
}

private struct HistoryRow: View {
    let item: HistoryItem
    @State private var hover = false
    @State private var copied = false

    var body: some View {
        Button {
            Paster.copy(item.text)
            copied = true
            DispatchQueue.main.asyncAfter(deadline: .now() + 1.2) { copied = false }
        } label: {
            HStack(alignment: .firstTextBaseline, spacing: 18) {
                Text(item.date.formatted(.dateTime.hour().minute()))
                    .font(.system(size: 12, design: .monospaced))
                    .foregroundStyle(.tertiary)
                    .frame(width: 62, alignment: .leading)
                Text(item.text)
                    .font(.system(size: 14))
                    .lineSpacing(3)
                    .lineLimit(3)
                    .frame(maxWidth: .infinity, alignment: .leading)
                Group {
                    if copied {
                        Icon("check", size: 14)
                    } else if hover {
                        Icon("copy", size: 14)
                    } else {
                        Text(item.date.formatted(.relative(presentation: .named)))
                    }
                }
                .font(.system(size: 12))
                .foregroundStyle(.secondary)
            }
            .padding(.vertical, 14)
            .padding(.horizontal, 14)
            .background(RoundedRectangle(cornerRadius: Radius.inner, style: .circular)
                .fill(hover ? Color.primary.opacity(0.04) : .clear))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .onHover { hover = $0 }
    }
}

// MARK: - Style

struct StylePage: View {
    @EnvironmentObject var app: AppState
    @AppStorage(Prefs.style) private var style = WritingStyle.clean.rawValue
    @AppStorage(Prefs.polish) private var polish = true
    @AppStorage(Prefs.language) private var language = "auto"

    var body: some View {
        VStack(alignment: .leading, spacing: 18) {
            PageHeader("Style", subtitle: "How Sotto writes what you say.")

            Card(padding: 18) {
                CardRow(title: "Polish",
                        info: "Removes filler words, fixes punctuation and applies your style. Runs on Groq when that's your engine, otherwise on Apple Intelligence on this Mac. Off pastes exactly what was heard.") {
                    Toggle("", isOn: $polish).labelsHidden().toggleStyle(.switch)
                }
                .padding(.horizontal, 6)
            }

            Card {
                VStack(alignment: .leading, spacing: 16) {
                    CardLabel("Voice")
                    LazyVGrid(columns: [GridItem(.adaptive(minimum: 104), spacing: 12)], spacing: 12) {
                        ForEach(WritingStyle.allCases) { s in
                            StyleTile(style: s, selected: style == s.rawValue) { style = s.rawValue }
                        }
                    }
                }
                .disabled(!polish)
                .opacity(polish ? 1 : 0.4)
            }

            PerAppCard()
                .disabled(!polish)
                .opacity(polish ? 1 : 0.4)

            Card(padding: 18) {
                CardRow(title: "Language",
                        info: "Auto-detect works for most people. Pick a language if short phrases come out in the wrong one.") {
                    Picker("", selection: $language) {
                        ForEach(Prefs.languages, id: \.code) { Text($0.name).tag($0.code) }
                    }
                    .labelsHidden()
                    .fixedSize()
                }
                .padding(.horizontal, 6)
            }
        }
        // The on-device model is per language.
        .onChange(of: language) { Task { await app.refreshOnDevice() } }
    }
}

private struct StyleTile: View {
    let style: WritingStyle
    let selected: Bool
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            VStack(alignment: .leading, spacing: 0) {
                HStack {
                    Icon(style.icon, size: 22)
                    Spacer()
                    InfoTip(style.instruction)
                }
                Spacer()
                Text(style.title)
                    .font(.system(size: 17, weight: .medium))
            }
            .padding(14)
            .frame(maxWidth: .infinity, minHeight: 104, alignment: .leading)
            .foregroundStyle(selected ? Color.onBrand : .primary)
            .lifted(fill: selected ? .brand : .tile, depth: selected ? 0.6 : 0.4)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .animation(.spring(duration: 0.25), value: selected)
    }
}

// MARK: - Words

struct WordsPage: View {
    @EnvironmentObject var app: AppState
    @State private var draft = ""

    var body: some View {
        VStack(alignment: .leading, spacing: 18) {
            PageHeader("Words", subtitle: "Names and terms Sotto should always spell your way.")

            Card {
                VStack(alignment: .leading, spacing: 18) {
                    HStack(spacing: 10) {
                        TextField("Add a word or name", text: $draft)
                            .textFieldStyle(.plain)
                            .font(.system(size: 14))
                            .padding(.horizontal, 14)
                            .frame(height: 38)
                            .sunken()
                            .onSubmit(add)
                        Button("Add", action: add)
                            .buttonStyle(BrandButtonStyle())
                            .disabled(draft.trimmingCharacters(in: .whitespaces).isEmpty)
                        InfoTip("Like a colleague’s name, “Kubernetes” or your company's name. Sotto passes these to the speech model so it spells them right.")
                    }
                    if app.vocabulary.isEmpty {
                        Text("No words yet.")
                            .font(.system(size: 17))
                            .foregroundStyle(.tertiary)
                            .frame(maxWidth: .infinity, minHeight: 70)
                    } else {
                        FlowLayout(spacing: 8) {
                            ForEach(app.vocabulary, id: \.self) { word in
                                WordChip(word: word) { app.vocabulary.removeAll { $0 == word } }
                            }
                        }
                    }
                }
            }
        }
    }

    private func add() {
        let word = draft.trimmingCharacters(in: .whitespacesAndNewlines)
        draft = ""
        guard !word.isEmpty, !app.vocabulary.contains(word) else { return }
        app.vocabulary.append(word)
    }
}

private struct WordChip: View {
    let word: String
    let remove: () -> Void
    @State private var hover = false

    var body: some View {
        HStack(spacing: 7) {
            Text(word).font(.system(size: 14))
            Button(action: remove) {
                Icon("close", size: 14)
                    .foregroundStyle(hover ? .primary : .tertiary)
            }
            .buttonStyle(.plain)
        }
        .padding(.leading, 13)
        .padding(.trailing, 11)
        .frame(height: 32)
        .lifted(Radius.inner, fill: .tile, depth: 0.25)
        .onHover { hover = $0 }
    }
}

// MARK: - Setup

struct SetupPage: View {
    @EnvironmentObject var app: AppState

    var body: some View {
        VStack(alignment: .leading, spacing: 18) {
            PageHeader("Setup", subtitle: app.isReady ? "All set." : "\(app.setupTotal) quick steps, then you're talking.")

            Card(padding: 18) {
                VStack(spacing: 0) {
                    step(1, done: app.engineReady, title: "Speech engine",
                         info: "Turns your voice into text. “On this Mac” is free and needs no account. You can switch any time on the Speech page.") {
                        EngineStepAction()
                    }
                    RowDivider()
                    step(2, done: app.micGranted, title: "Microphone",
                         info: "Sotto only listens while you hold the talk key.") {
                        Button("Allow") { app.requestMicrophone() }.buttonStyle(BrandButtonStyle())
                    }
                    RowDivider()
                    step(3, done: app.accessibilityGranted, title: "Accessibility",
                         info: "Lets Sotto notice the talk key from any app and paste text where your cursor is.") {
                        Button("Allow") { Permissions.requestAccessibility() }.buttonStyle(BrandButtonStyle())
                    }
                    if app.talkKey == .fn {
                        RowDivider()
                        step(4, done: app.fnReady, title: "fn key",
                             info: "In Keyboard settings, set “Press 🌐 key to” to “Do Nothing”, so fn doesn't open emoji or dictation. Or pick another talk key in Settings.") {
                            HStack(spacing: 8) {
                                Button("Open") { Permissions.openKeyboardSettings() }
                                Button("Done") { app.fnReady = true }.buttonStyle(BrandButtonStyle())
                            }
                        }
                    }
                }
                .padding(.horizontal, 6)
            }

            if app.isReady {
                HStack(spacing: 6) {
                    Text("Hold")
                    Keycap(label: app.talkKey.label)
                    Text("anywhere to talk.")
                }
                .font(.system(size: 14))
                .foregroundStyle(.secondary)
                .padding(.leading, 6)
            }
        }
    }

    private func step<Action: View>(_ n: Int, done: Bool, title: String, info: String,
                                    @ViewBuilder action: () -> Action) -> some View {
        HStack(spacing: 14) {
            ZStack {
                if done {
                    Icon("check", size: 22).foregroundStyle(Color.brand)
                } else {
                    Color.clear.sunken(11)
                    Text("\(n)")
                        .font(.system(size: 11, weight: .semibold))
                        .foregroundStyle(.secondary)
                }
            }
            .frame(width: 22, height: 22)
            InfoLabel(title, info: info)
                .font(.system(size: 14, weight: done ? .regular : .medium))
                .foregroundStyle(done ? .secondary : .primary)
            Spacer()
            if !done { action() }
        }
        .frame(minHeight: 54)
    }
}

// MARK: - Settings

struct SettingsPage: View {
    @EnvironmentObject var app: AppState
    @AppStorage(Prefs.handsFree) private var handsFree = true
    @AppStorage(Prefs.sounds) private var sounds = true
    @AppStorage(Prefs.liveWords) private var liveWords = false
    @AppStorage(Prefs.commands) private var commands = true

    var body: some View {
        VStack(alignment: .leading, spacing: 22) {
            PageHeader("Settings")

            section("Talking") {
                CardRow(title: "Talk key", info: "Hold it to talk, let go to paste. fn is easiest. Use a right-hand key if fn is busy.") {
                    Picker("", selection: Binding(get: { app.talkKey }, set: { app.setTalkKey($0) })) {
                        ForEach(TalkKey.allCases) { Text($0.label).tag($0) }
                    }
                    .labelsHidden()
                    .fixedSize()
                }
                RowDivider()
                CardRow(title: "Hands-free", info: "Double-tap the talk key to keep listening without holding it. Tap once more to stop.") {
                    Toggle("", isOn: $handsFree).labelsHidden().toggleStyle(.switch)
                }
                RowDivider()
                CardRow(title: "Sounds", info: "A soft tick when Sotto starts and stops listening.") {
                    Toggle("", isOn: $sounds).labelsHidden().toggleStyle(.switch)
                }
                RowDivider()
                CardRow(title: "Voice commands", info: "Start with “Sotto” and say what to do: “Sotto, make this more formal” rewrites the selected text; with nothing selected, “Sotto, write a thank-you note” writes new text. Runs on Apple Intelligence, or Groq if that's your engine.") {
                    Toggle("", isOn: $commands).labelsHidden().toggleStyle(.switch)
                }
                RowDivider()
                CardRow(title: "Instant start", info: "Keeps the microphone ready while Sotto runs, so it starts listening the moment you press the key. macOS shows the orange mic dot the whole time. When off, the mic opens on your key press and stays ready for 30 seconds after you finish.") {
                    Toggle("", isOn: Binding(get: { Prefs.bool(Prefs.instantStart) },
                                             set: { app.setInstantStart($0) }))
                        .labelsHidden().toggleStyle(.switch)
                }
                RowDivider()
                CardRow(title: "Show words while speaking", info: "Shows what you're saying in the pill as you talk, using the on-device speech model. Off keeps the pill to just the waveform.") {
                    Toggle("", isOn: $liveWords).labelsHidden().toggleStyle(.switch)
                        .disabled(app.onDeviceState != .installed)
                }
            }

            section("General") {
                CardRow(title: "Open at login") {
                    Toggle("", isOn: Binding(get: { app.launchAtLogin }, set: { app.launchAtLogin = $0 }))
                        .labelsHidden()
                        .toggleStyle(.switch)
                }
            }

            section("Data") {
                CardRow(title: "History", info: "Your dictations are kept only on this Mac. Clearing also resets your stats.") {
                    Button("Clear", role: .destructive) { app.clearHistory() }
                        .disabled(app.history.isEmpty)
                }
            }

            HStack(spacing: 4) {
                Text("Sotto \(Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "")")
                Text("·")
                Text("Icons by")
                Link("Mynaui", destination: URL(string: "https://mynaui.com/icons")!)
                Text("· MIT")
            }
            .font(.system(size: 11.5))
            .foregroundStyle(.tertiary)
            .padding(.leading, 8)
        }
    }

    private func section<Content: View>(_ title: String, info: String? = nil,
                                        @ViewBuilder content: () -> Content) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            CardLabel(title, info: info).padding(.leading, 8)
            Card(padding: 14) {
                VStack(spacing: 0) { content() }.padding(.horizontal, 10)
            }
        }
    }
}
