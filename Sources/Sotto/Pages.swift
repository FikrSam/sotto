import AppKit
import SwiftUI

// MARK: - Home: greeting, history, stats

struct HomePage: View {
    @EnvironmentObject var app: AppState
    @Binding var page: Page
    @State private var query = ""
    @State private var searching = false
    @State private var limit = 150

    private var matches: [HistoryItem] {
        let q = query.trimmingCharacters(in: .whitespaces)
        return q.isEmpty ? app.history : app.history.filter {
            $0.text.localizedCaseInsensitiveContains(q) || ($0.raw?.localizedCaseInsensitiveContains(q) ?? false)
        }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 30) {
            greeting
            HStack(alignment: .top, spacing: 24) {
                history.frame(maxWidth: .infinity)
                side.frame(width: 240)
            }
        }
    }

    // MARK: Greeting

    private var greeting: some View {
        HStack(spacing: 10) {
            if app.isReady {
                Text("Hey \(Self.firstName), hold")
                ForEach(app.shortcut.parts, id: \.self) { Keycap(label: $0, size: 22) }
                Text("to talk")
            } else {
                Text("Hey \(Self.firstName), let's get you set up")
                Button("Finish setup") { page = .setup }.buttonStyle(BrandButtonStyle())
            }
        }
        .font(.app(28, .semibold))
    }

    private static var firstName: String {
        NSFullUserName().split(separator: " ").first.map(String.init) ?? "there"
    }

    // MARK: History

    private var history: some View {
        let shown = Array(matches.prefix(limit))
        return VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 10) {
                SectionLabel(query.isEmpty ? "Recent dictations" : "Search results")
                Spacer()
                if searching {
                    HStack(spacing: 6) {
                        Icon("search", size: 13).foregroundStyle(.secondary)
                        TextField("Search", text: $query).textFieldStyle(.plain).font(.app(13.5))
                    }
                    .padding(.horizontal, 10)
                    .frame(width: 220, height: 30)
                    .sunken()
                }
                Button {
                    searching.toggle()
                    if !searching { query = "" }
                } label: {
                    Icon(searching ? "close" : "search", size: 16).foregroundStyle(.secondary).frame(width: 28, height: 28)
                }
                .buttonStyle(.plain)
                .accessibilityLabel(searching ? "Close search" : "Search")
            }

            if shown.isEmpty {
                Card {
                    Text(app.history.isEmpty ? "Your dictations will show up here." : "No matches.")
                        .font(.app(15))
                        .foregroundStyle(.tertiary)
                        .frame(maxWidth: .infinity, minHeight: 110)
                }
            } else {
                ForEach(Self.groups(shown), id: \.title) { group in
                    VStack(alignment: .leading, spacing: 8) {
                        Text(group.title)
                            .font(.app(12.5, .medium))
                            .foregroundStyle(.tertiary)
                            .padding(.leading, 4)
                            .padding(.top, 6)
                        Card(padding: 0) {
                            LazyVStack(spacing: 0) {
                                ForEach(group.items) { item in
                                    HistoryRow(item: item)
                                    if item.id != group.items.last?.id { RowDivider() }
                                }
                            }
                        }
                    }
                }
                if matches.count > limit {
                    Button("Show more") { limit += 150 }
                        .buttonStyle(QuietButtonStyle())
                        .frame(maxWidth: .infinity)
                }
            }
        }
    }

    // MARK: Side column

    private var side: some View {
        let s = app.stats
        return VStack(spacing: 16) {
            Card(padding: 24) {
                VStack(alignment: .leading, spacing: 16) {
                    stat(s.wordsAll.formatted(), "total words")
                    stat("\(s.wpm)", "words per minute")
                    stat("\(s.streak)", s.streak == 1 ? "day streak" : "days streak")
                }
            }
            Card(padding: 22) {
                VStack(alignment: .leading, spacing: 8) {
                    Text("Tip").font(.app(15, .semibold))
                    Text(Self.tip).font(.app(13.5)).foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
        }
    }

    private func stat(_ value: String, _ label: String) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 8) {
            Text(value).font(.app(30, .regular)).monospacedDigit()
            Text(label).font(.app(15)).foregroundStyle(.secondary)
        }
    }

    /// One tip a day.
    private static var tip: String {
        let tips = [
            "Select text and say “Sotto, make this more formal” to rewrite it.",
            "Double-tap your talk key to keep talking without holding it.",
            "Add names to the Dictionary so Sotto always spells them right.",
            "Save text you type often as a Snippet, then just say its trigger.",
            "Press esc while talking to cancel.",
        ]
        let day = Calendar.current.ordinality(of: .day, in: .era, for: Date()) ?? 0
        return tips[day % tips.count]
    }

    struct Group { let title: String; let items: [HistoryItem] }

    /// Today, Yesterday, then one group per day.
    static func groups(_ items: [HistoryItem]) -> [Group] {
        let cal = Calendar.current
        var order: [String] = []
        var byTitle: [String: [HistoryItem]] = [:]
        for item in items {
            let title: String
            if cal.isDateInToday(item.date) { title = "Today" }
            else if cal.isDateInYesterday(item.date) { title = "Yesterday" }
            else if cal.isDate(item.date, equalTo: Date(), toGranularity: .year) {
                title = item.date.formatted(.dateTime.weekday(.wide).month(.wide).day())
            } else {
                title = item.date.formatted(.dateTime.month(.wide).day().year())
            }
            if byTitle[title] == nil { order.append(title) }
            byTitle[title, default: []].append(item)
        }
        return order.map { Group(title: $0, items: byTitle[$0] ?? []) }
    }
}

// MARK: - Insights

struct InsightsPage: View {
    @EnvironmentObject var app: AppState

    var body: some View {
        let s = app.stats
        let days = s.recentWords(30)
        VStack(alignment: .leading, spacing: 18) {
            PageHeader("Insights", subtitle: "Your voice, over time.")

            VoiceCard(days: days, words: days.reduce(0, +), dictations: s.recentCount(30))

            Card(padding: 0) {
                HStack(spacing: 0) {
                    StatCell(value: "\(s.wpm)", unit: "wpm", label: "Speaking speed",
                             info: "How fast you talk on average. Most people type about 40 wpm.")
                    divider
                    StatCell(value: "\(s.minutesSaved)", unit: "min", label: "Time saved",
                             info: "Time you'd have spent typing the same words at 40 wpm, minus the time spent talking.")
                    divider
                    StatCell(value: s.wordsAll.formatted(), unit: "words", label: "All time",
                             info: "Every word you've dictated with Sotto.")
                    divider
                    StatCell(value: "\(s.streak)", unit: s.streak == 1 ? "day" : "days", label: "Streak",
                             info: "Days in a row you've dictated something.")
                }
                .fixedSize(horizontal: false, vertical: true)
            }
        }
    }

    private var divider: some View {
        Rectangle().fill(Color.line).frame(width: 1).padding(.vertical, 20)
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
                            .font(.app(54, .medium))
                            .monospacedDigit()
                            .contentTransition(.numericText())
                        Text(words == 1 ? "word" : "words")
                            .font(.app(20))
                            .foregroundStyle(.secondary)
                    }
                    Text(caption)
                        .font(.app(13))
                        .foregroundStyle(.secondary)
                }
                VoiceBars(values: days)
                    .frame(height: 112)
                HStack {
                    Text("30 days ago")
                    Spacer()
                    Text("Today")
                }
                .font(.app(11.5))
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
                        .fill(Color.brand)
                        .opacity(v == 0 ? 0.16 : (i == values.count - 1 ? 1 : 0.8))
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
                    .font(.app(34, .medium))
                    .monospacedDigit()
                    .contentTransition(.numericText())
                Text(unit)
                    .font(.app(14))
                    .foregroundStyle(.secondary)
            }
        }
        .padding(.horizontal, 24)
        .padding(.vertical, 22)
        .frame(maxWidth: .infinity, alignment: .leading)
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
            .font(.app(12, .medium))
            .foregroundStyle(.secondary)
        }
        .buttonStyle(.plain)
    }
}

/// Filled ink/cream button.
struct BrandButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.app(13, .semibold))
            .foregroundStyle(Color.onBrand)
            .padding(.horizontal, 14)
            .padding(.vertical, 6)
            .lifted(Radius.inner, fill: .brand, depth: configuration.isPressed ? 0.1 : 0.35)
            .offset(y: configuration.isPressed ? 0.5 : 0)
    }
}

// MARK: - History rows

private struct HistoryRow: View {
    @EnvironmentObject var app: AppState
    let item: HistoryItem
    @State private var hover = false
    @State private var showOriginal = false
    @State private var copied = false

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 18) {
            Text(item.date.formatted(.dateTime.hour().minute()))
                .font(.app(12))
                .monospacedDigit()
                .foregroundStyle(.tertiary)
                .frame(width: 70, alignment: .leading)
            VStack(alignment: .leading, spacing: 4) {
                if showOriginal, let raw = item.raw {
                    Text("Before clean-up").font(.app(11.5, .semibold)).foregroundStyle(.secondary)
                    Text(raw).font(.app(14)).foregroundStyle(.secondary).lineSpacing(3)
                } else {
                    Text(item.text).font(.app(14)).lineSpacing(3).lineLimit(4)
                }
            }
            .textSelection(.enabled)
            .frame(maxWidth: .infinity, alignment: .leading)
            HStack(spacing: 2) {
                action(copied ? "check" : "copy", copied ? "Copied" : "Copy") {
                    Paster.copy(showOriginal ? (item.raw ?? item.text) : item.text)
                    copied = true
                    DispatchQueue.main.asyncAfter(deadline: .now() + 1.2) { copied = false }
                }
                if item.raw != nil {
                    action("undo", showOriginal ? "Show cleaned-up text" : "Undo AI edit: show what you said") {
                        showOriginal.toggle()
                    }
                }
                action("trash", "Delete") { app.deleteHistory(item) }
            }
            .opacity(hover || showOriginal || copied ? 1 : 0)
        }
        .padding(.vertical, 14)
        .padding(.horizontal, 20)
        .background(Color.primary.opacity(hover ? 0.035 : 0))
        .onHover { hover = $0 }
    }

    private func action(_ icon: String, _ help: String, _ run: @escaping () -> Void) -> some View {
        Button(action: run) {
            Icon(icon, size: 15)
                .foregroundStyle(.secondary)
                .frame(width: 28, height: 28)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .help(help)
        .accessibilityLabel(help)
    }
}

// MARK: - Style

struct StylePage: View {
    @EnvironmentObject var app: AppState
    @AppStorage(Prefs.style) private var style = WritingStyle.clean.rawValue
    @AppStorage(Prefs.cleanup) private var cleanupRaw = Prefs.currentCleanup.rawValue
    private var polish: Bool { cleanupRaw != Cleanup.none.rawValue }

    var body: some View {
        VStack(alignment: .leading, spacing: 18) {
            PageHeader("Style", subtitle: "How Sotto writes what you say.")

            Card {
                VStack(alignment: .leading, spacing: 16) {
                    CardLabel("Clean-up", info: "How much Sotto rewrites what you said. Runs on Groq when that's your engine, otherwise on Apple Intelligence on this Mac. Each dictation keeps what you said, so you can undo the edit from History.")
                    LazyVGrid(columns: [GridItem(.adaptive(minimum: 170), spacing: 12)], spacing: 12) {
                        ForEach(Cleanup.allCases) { level in
                            CleanupTile(level: level, selected: cleanupRaw == level.rawValue) {
                                cleanupRaw = level.rawValue
                            }
                        }
                    }
                }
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

        }
    }
}

private struct CleanupTile: View {
    let level: Cleanup
    let selected: Bool
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            VStack(alignment: .leading, spacing: 6) {
                Text(level.title).font(.app(16, .semibold))
                Text(level.summary).font(.app(12.5)).opacity(0.7)
                Spacer(minLength: 10)
                Text(level.example)
                    .font(.app(12.5))
                    .opacity(0.55)
                    .lineLimit(2)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .padding(14)
            .frame(maxWidth: .infinity, minHeight: 124, alignment: .topLeading)
            .foregroundStyle(selected ? Color.onBrand : .primary)
            .lifted(fill: selected ? .brand : .tile, depth: selected ? 0.6 : 0.4)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .animation(.spring(duration: 0.25), value: selected)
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
                    .font(.app(17, .medium))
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

// MARK: - Dictionary

struct DictionaryPage: View {
    @EnvironmentObject var app: AppState
    @State private var adding = false
    @State private var query = ""

    private var entries: [WordEntry] {
        let q = query.trimmingCharacters(in: .whitespaces)
        return q.isEmpty ? app.dictionary : app.dictionary.filter {
            $0.word.localizedCaseInsensitiveContains(q) || ($0.heardAs?.localizedCaseInsensitiveContains(q) ?? false)
        }
    }

    var body: some View {
        ListPage(title: "Dictionary", subtitle: "Names and terms Sotto should spell your way.",
                 query: $query, addTitle: "Add new", add: { adding = true }) {
            if entries.isEmpty {
                EmptyList(text: app.dictionary.isEmpty ? "No words yet. Add names, jargon or anything Sotto gets wrong." : "No matches.")
            } else {
                Card(padding: 0) {
                    LazyVStack(spacing: 0) {
                        ForEach(entries) { entry in
                            ListRow(remove: { app.dictionary.removeAll { $0.id == entry.id } }) {
                                if let heard = entry.heardAs, !heard.isEmpty {
                                    Text("\(heard) → \(entry.word)")
                                } else {
                                    Text(entry.word)
                                }
                            }
                            if entry.id != entries.last?.id { RowDivider() }
                        }
                    }
                }
            }
        }
        .sheet(isPresented: $adding) { AddWordSheet().environmentObject(app) }
    }
}

private struct AddWordSheet: View {
    @EnvironmentObject var app: AppState
    @Environment(\.dismiss) private var dismiss
    @State private var correct = false
    @State private var word = ""
    @State private var heardAs = ""

    var body: some View {
        DialogShell(title: "Add to dictionary", confirm: "Add word", canConfirm: !word.trimmed.isEmpty
                    && (!correct || !heardAs.trimmed.isEmpty), confirmAction: add) {
            SettingRow(title: "Correct a misspelling", detail: "Replace something Sotto keeps getting wrong.") {
                Toggle("", isOn: $correct).labelsHidden().toggleStyle(MonoSwitch())
            }
            .padding(.vertical, -8)
            if correct {
                DialogField(prompt: "What Sotto writes now, like “cooper netties”", text: $heardAs)
            }
            DialogField(prompt: correct ? "What it should be, like “Kubernetes”" : "Add a new word", text: $word)
                .onSubmit(add)
        }
    }

    private func add() {
        let w = word.trimmed, h = heardAs.trimmed
        guard !w.isEmpty, !correct || !h.isEmpty else { return }
        app.dictionary.removeAll { $0.word.caseInsensitiveCompare(w) == .orderedSame && ($0.heardAs ?? "") == (correct ? h : "") }
        app.dictionary.insert(WordEntry(word: w, heardAs: correct ? h : nil), at: 0)
        dismiss()
    }
}

// MARK: - Snippets

struct SnippetsPage: View {
    @EnvironmentObject var app: AppState
    @State private var adding = false
    @State private var query = ""

    private var snippets: [Snippet] {
        let q = query.trimmingCharacters(in: .whitespaces)
        return q.isEmpty ? app.snippets : app.snippets.filter {
            $0.trigger.localizedCaseInsensitiveContains(q) || $0.text.localizedCaseInsensitiveContains(q)
        }
    }

    var body: some View {
        ListPage(title: "Snippets", subtitle: "Say a trigger, get the full text.",
                 query: $query, addTitle: "Add new", add: { adding = true }) {
            if snippets.isEmpty {
                EmptyList(text: app.snippets.isEmpty ? "No snippets yet. Save an address, a link or a reply you type often." : "No matches.")
            } else {
                Card(padding: 0) {
                    LazyVStack(spacing: 0) {
                        ForEach(snippets) { snippet in
                            ListRow(remove: { app.snippets.removeAll { $0.id == snippet.id } }) {
                                Text("\(snippet.trigger) → \(snippet.text.replacingOccurrences(of: "\n", with: " "))")
                            }
                            if snippet.id != snippets.last?.id { RowDivider() }
                        }
                    }
                }
            }
        }
        .sheet(isPresented: $adding) { AddSnippetSheet().environmentObject(app) }
    }
}

private struct AddSnippetSheet: View {
    @EnvironmentObject var app: AppState
    @Environment(\.dismiss) private var dismiss
    @State private var trigger = ""
    @State private var text = ""

    var body: some View {
        DialogShell(title: "Add snippet", confirm: "Add snippet",
                    canConfirm: !trigger.trimmed.isEmpty && !text.trimmed.isEmpty, confirmAction: add) {
            DialogField(prompt: "Trigger, like “my address”", text: $trigger)
            TextField("What Sotto writes instead", text: $text, axis: .vertical)
                .textFieldStyle(.plain)
                .font(.app(14))
                .lineLimit(4...10)
                .padding(12)
                .sunken()
        }
    }

    private func add() {
        let t = trigger.trimmed, body = text.trimmed
        guard !t.isEmpty, !body.isEmpty else { return }
        app.snippets.removeAll { $0.trigger.caseInsensitiveCompare(t) == .orderedSame }
        app.snippets.insert(Snippet(trigger: t, text: body), at: 0)
        dismiss()
    }
}

// MARK: - List building blocks

/// Header with search and an Add button, then the list, at a comfortable width.
private struct ListPage<Content: View>: View {
    let title: String
    let subtitle: String
    @Binding var query: String
    let addTitle: String
    let add: () -> Void
    @ViewBuilder var content: Content
    @State private var searching = false

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            PageHeader(title, subtitle: subtitle) {
                Button(addTitle, action: add).buttonStyle(BrandButtonStyle())
            }
            HStack {
                Spacer()
                if searching {
                    HStack(spacing: 6) {
                        Icon("search", size: 13).foregroundStyle(.secondary)
                        TextField("Search", text: $query).textFieldStyle(.plain).font(.app(13.5))
                    }
                    .padding(.horizontal, 10)
                    .frame(width: 220, height: 30)
                    .sunken()
                }
                Button {
                    searching.toggle()
                    if !searching { query = "" }
                } label: {
                    Icon(searching ? "close" : "search", size: 16).foregroundStyle(.secondary).frame(width: 28, height: 28)
                }
                .buttonStyle(.plain)
                .accessibilityLabel(searching ? "Close search" : "Search")
            }
            .padding(.bottom, 12)
            content
        }
        .frame(maxWidth: 820)
        .frame(maxWidth: .infinity)
    }
}

private struct ListRow<Label: View>: View {
    let remove: () -> Void
    @ViewBuilder var label: Label
    @State private var hover = false

    var body: some View {
        HStack(spacing: 12) {
            label
                .font(.app(14.5))
                .lineLimit(1)
                .truncationMode(.tail)
                .frame(maxWidth: .infinity, alignment: .leading)
            RemoveButton(action: remove).opacity(hover ? 1 : 0)
        }
        .padding(.horizontal, 20)
        .frame(minHeight: 52)
        .background(Color.primary.opacity(hover ? 0.035 : 0))
        .onHover { hover = $0 }
    }
}

private struct EmptyList: View {
    let text: String
    var body: some View {
        Card {
            Text(text)
                .font(.app(14))
                .foregroundStyle(.tertiary)
                .multilineTextAlignment(.center)
                .frame(maxWidth: .infinity, minHeight: 110)
        }
    }
}

/// A small dialog: title, fields, Cancel and a confirm button.
struct DialogShell<Content: View>: View {
    let title: String
    let confirm: String
    let canConfirm: Bool
    let confirmAction: () -> Void
    @ViewBuilder var content: Content
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            Text(title).font(.app(18, .semibold))
            content
            HStack {
                Spacer()
                Button("Cancel") { dismiss() }
                    .buttonStyle(QuietButtonStyle())
                    .keyboardShortcut(.cancelAction)
                Button(confirm, action: confirmAction)
                    .buttonStyle(BrandButtonStyle())
                    .keyboardShortcut(.defaultAction)
                    .disabled(!canConfirm)
            }
            .padding(.top, 4)
        }
        .padding(24)
        .frame(width: 440)
        .background(Color.sheet)
        .tint(Color.control)
    }
}

struct DialogField: View {
    let prompt: String
    @Binding var text: String
    var body: some View {
        TextField(prompt, text: $text)
            .textFieldStyle(.plain)
            .font(.app(14))
            .padding(.horizontal, 12)
            .frame(height: 38)
            .sunken()
    }
}

private extension String {
    var trimmed: String { trimmingCharacters(in: .whitespacesAndNewlines) }
}

private struct RemoveButton: View {
    let action: () -> Void
    @State private var hover = false

    var body: some View {
        Button(action: action) {
            Icon("trash", size: 15)
                .foregroundStyle(hover ? .primary : .tertiary)
                .frame(width: 28, height: 28)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .help("Remove")
        .accessibilityLabel("Remove")
        .onHover { hover = $0 }
    }
}

// MARK: - Setup

struct SetupPage: View {
    @EnvironmentObject var app: AppState
    @State private var pickingLanguages = false

    var body: some View {
        VStack(alignment: .leading, spacing: 18) {
            PageHeader("Setup", subtitle: app.isReady ? "All set." : "\(app.setupTotal) quick steps, then you're talking.")

            Card(padding: 18) {
                VStack(spacing: 0) {
                    step(1, done: app.languagesConfirmed, title: "Languages you speak",
                         info: "Sotto listens only for these, so your words never come out in a language you don't use. English is ticked; add any others.") {
                        Button("Choose") { pickingLanguages = true }.buttonStyle(BrandButtonStyle())
                    }
                    RowDivider()
                    step(2, done: app.engineReady, title: "Speech engine",
                         info: "Turns your voice into text. “On this Mac” is free and needs no account. You can switch any time on the Speech page.") {
                        EngineStepAction()
                    }
                    RowDivider()
                    step(3, done: app.micGranted, title: "Microphone",
                         info: "Sotto only listens while you hold the talk key.") {
                        Button("Allow") { app.requestMicrophone() }.buttonStyle(BrandButtonStyle())
                    }
                    RowDivider()
                    step(4, done: app.accessibilityGranted, title: "Accessibility",
                         info: "Lets Sotto notice the talk key from any app and paste text where your cursor is.") {
                        Button("Allow") { Permissions.requestAccessibility() }.buttonStyle(BrandButtonStyle())
                    }
                    if app.shortcut.mods.contains(.fn) {
                        RowDivider()
                        step(5, done: app.fnReady, title: "fn key",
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
                    ForEach(app.shortcut.parts, id: \.self) { Keycap(label: $0) }
                    Text("anywhere to talk.")
                }
                .font(.app(14))
                .foregroundStyle(.secondary)
                .padding(.leading, 6)
            }
        }
        .sheet(isPresented: $pickingLanguages) { LanguagePicker().environmentObject(app) }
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
                        .font(.app(11, .semibold))
                        .foregroundStyle(.secondary)
                }
            }
            .frame(width: 22, height: 22)
            InfoLabel(title, info: info)
                .font(.app(14, done ? .regular : .medium))
                .foregroundStyle(done ? .secondary : .primary)
            Spacer()
            if !done { action() }
        }
        .frame(minHeight: 54)
    }
}

