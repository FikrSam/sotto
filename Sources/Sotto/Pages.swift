import AppKit
import SwiftUI

// MARK: - Home: greeting, history, stats

struct HomePage: View {
    @EnvironmentObject var app: AppState
    @Binding var page: Page
    @State private var query = ""
    @State private var limit = 150

    private var matches: [HistoryItem] {
        let q = query.trimmingCharacters(in: .whitespaces)
        return q.isEmpty ? app.history : app.history.filter {
            $0.text.localizedCaseInsensitiveContains(q) || ($0.raw?.localizedCaseInsensitiveContains(q) ?? false)
        }
    }

    @Environment(\.roomy) private var roomy

    var body: some View {
        VStack(alignment: .leading, spacing: roomy ? 44 : 32) {
            greeting
            history
        }
    }

    // MARK: Header

    private var greeting: some View {
        HStack(spacing: 10) {
            if app.isReady {
                HStack(spacing: 10) {
                    Text("Hold")
                    ForEach(app.shortcut.parts, id: \.self) { Keycap(label: $0, size: roomy ? 27 : 22) }
                    Text("to talk")
                }
                .accessibilityElement(children: .combine)
            } else {
                Text("Almost ready")
                Button("Finish setup") { page = .setup }.buttonStyle(BrandButtonStyle())
            }
            Spacer(minLength: 12)
            if !app.history.isEmpty {
                HStack(spacing: 16) {
                    stat("words", app.stats.wordsAll.formatted(), "words in total")
                    stat("speed", "\(app.stats.wpm)", "words per minute")
                    stat("streak", "\(app.stats.streak)", app.stats.streak == 1 ? "day in a row" : "days in a row")
                }
                SearchControl(query: $query)
            }
        }
        .font(.app(roomy ? 34 : 28, .semibold))
        .lineLimit(1)
    }

    private func stat(_ icon: String, _ value: String, _ meaning: String) -> some View {
        HStack(spacing: 6) {
            Icon(icon, size: roomy ? 18 : 16).foregroundStyle(Color.accent)
            Text(value).font(.app(roomy ? 16 : 14, .medium)).foregroundStyle(Color.text)
        }
        .fixedSize()
        .help("\(value) \(meaning)")
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(value) \(meaning)")
    }

    // MARK: History

    private var history: some View {
        // Searching looks through everything; otherwise the newest gets its own card.
        let latest = query.trimmed.isEmpty ? app.history.first : nil
        let shown = Array(matches.dropFirst(latest == nil ? 0 : 1).prefix(limit))
        return VStack(alignment: .leading, spacing: 32) {
            if let latest {
                PageSection("Latest") {
                    LatestCard(item: latest).id(latest.id).transition(.opacity)
                }
            } else if app.history.isEmpty {
                empty
            } else if shown.isEmpty {
                NoMatches(query: query)
            }
            ForEach(Self.groups(shown), id: \.title) { group in
                PageSection(group.title) {
                    ListBox { ForEach(group.items) { HistoryRow(item: $0) } }
                }
            }
            if matches.count > limit + (latest == nil ? 0 : 1) {
                IconButton("more", "Show more", kind: .quiet) { limit += 150 }
                    .frame(maxWidth: .infinity)
            }
        }
        .animation(.smooth(duration: 0.3), value: latest?.id)
    }

    /// Before your first dictation: what Sotto will do with it.
    @ViewBuilder private var empty: some View {
        if Prefs.currentCleanup == .none {
            PageSection("Your words land here") { example(raw: nil) }
        } else {
            PageSection("Talk like you talk") { example(raw: "um so I think we should, uh, ship it friday") }
        }
    }

    private func example(raw: String?) -> some View {
        BeforeAfter(raw: raw, text: "So I think we should ship it Friday.")
            .padding(roomy ? 32 : 24)
            .lifted()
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
    @Environment(\.roomy) private var roomy

    var body: some View {
        let s = app.stats
        let days = s.recentWords(30)
        VStack(alignment: .leading, spacing: 12) {
            PageHeader("Insights").padding(.bottom, -12)

            VoiceCard(days: days, dictations: s.recentCount(30))

            LazyVGrid(columns: StylePage.columns(4), spacing: 12) {
                StatTile(icon: "speed", value: s.wordsAll == 0 ? "–" : "\(s.wpm)", unit: "wpm",
                         info: "How fast you talk on average. Most people type about 40 wpm.")
                StatTile(icon: "saved", value: "\(s.minutesSaved)", unit: "min saved",
                         info: "Time you'd have spent typing the same words at 40 wpm, minus the time spent talking.")
                StatTile(icon: "words", value: s.wordsAll.formatted(), unit: "words in all",
                         info: "Every word you've dictated with Sotto.")
                StatTile(icon: "streak", value: "\(s.streak)", unit: s.streak == 1 ? "day in a row" : "days in a row",
                         info: "Days in a row you've dictated something.")
            }
        }
    }
}

/// The last 30 days, drawn like the logo. Point at a day and the headline
/// shows that day instead of the total.
private struct VoiceCard: View {
    let days: [Int]
    let dictations: Int
    @State private var day: Int?
    @Environment(\.roomy) private var roomy

    private var total: Int { days.reduce(0, +) }

    var body: some View {
        let shown = day.map { days[$0] } ?? total
        VStack(alignment: .leading, spacing: roomy ? 44 : 32) {
            HStack(alignment: .firstTextBaseline) {
                HStack(alignment: .firstTextBaseline, spacing: 8) {
                    Text(shown.formatted())
                        .font(.app(roomy ? 64 : 54, .medium))
                        .contentTransition(.numericText())
                    Text(shown == 1 ? "word" : "words")
                        .font(.app(22))
                        .foregroundStyle(Color.soft)
                }
                Spacer()
                VStack(alignment: .trailing, spacing: 4) {
                    Text(day.map(date) ?? "Last 30 days").font(.app(14, .medium))
                    // Kept in place while pointing at a day, so nothing jumps.
                    Text(caption).font(.app(13)).foregroundStyle(Color.soft).opacity(day == nil ? 1 : 0)
                }
            }
            .animation(.snappy(duration: 0.2), value: day)

            VoiceBars(values: days, day: $day, label: { "\(date($0)), \(days[$0]) words" })
                .frame(height: roomy ? 280 : 180)
        }
        .padding(roomy ? 36 : 28)
        .lifted()
    }

    private func date(_ i: Int) -> String {
        if i == days.count - 1 { return "Today" }
        let d = Calendar.current.date(byAdding: .day, value: i - (days.count - 1), to: Date())!
        return d.formatted(.dateTime.weekday(.wide).month().day())
    }

    private var caption: String {
        guard total > 0 else { return "Your first words will start the line" }
        let pages = Double(total) / 300
        let pageText = pages < 1 ? "Less than a page" : "About \(Int(pages.rounded())) \(pages.rounded() == 1 ? "page" : "pages")"
        return "\(pageText) · \(dictations) \(dictations == 1 ? "dictation" : "dictations")"
    }
}

private struct VoiceBars: View {
    let values: [Int]
    @Binding var day: Int?
    let label: (Int) -> String
    @State private var grown = false

    var body: some View {
        GeometryReader { geo in
            let slot = geo.size.width / CGFloat(max(1, values.count))
            let bar = min(20, max(6, slot * 0.5))
            let most = max(1, values.max() ?? 1)
            HStack(spacing: 0) {
                ForEach(values.indices, id: \.self) { i in
                    let v = values[i]
                    let full = v == 0 ? bar : max(bar * 1.4, CGFloat(v) / CGFloat(most) * geo.size.height)
                    Capsule()
                        .fill(Color.accent)
                        .opacity(day == i ? 1 : (v == 0 ? 0.16 : (day == nil ? 0.9 : 0.45)))
                        .frame(width: bar, height: grown ? full : bar)
                        .animation(.spring(duration: 0.6, bounce: 0.2).delay(Double(i) * 0.012), value: grown)
                        .frame(width: slot, height: geo.size.height)
                        .contentShape(Rectangle())
                        .accessibilityElement()
                        .accessibilityLabel(label(i))
                }
            }
            .animation(.easeOut(duration: 0.12), value: day)
            .onContinuousHover { phase in
                switch phase {
                case .active(let p): day = min(values.count - 1, max(0, Int(p.x / slot)))
                case .ended: day = nil
                }
            }
        }
        .onAppear { grown = true }
    }
}

/// One number: its icon on top, the figure below, like the other tiles.
private struct StatTile: View {
    let icon: String
    let value: String
    let unit: String
    let info: String
    @Environment(\.roomy) private var roomy

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Icon(icon, size: 22).foregroundStyle(Color.accent)
            Spacer(minLength: 16)
            Text(value)
                .font(.app(roomy ? 34 : 28, .medium))
                .contentTransition(.numericText())
            Text(unit)
                .font(.app(13))
                .foregroundStyle(Color.soft)
        }
        .lineLimit(1)
        .padding(roomy ? 22 : 18)
        .frame(maxWidth: .infinity, minHeight: roomy ? 164 : 132, alignment: .leading)
        .lifted()
        .help(info)
        .accessibilityElement(children: .combine)
        .accessibilityHint(info)
    }
}

/// The main button: white, or black in light mode.
struct BrandButtonStyle: ButtonStyle {
    @Environment(\.isEnabled) private var isEnabled

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.app(13, .semibold))
            .foregroundStyle(Color.onBrand)
            .padding(.horizontal, 14)
            .padding(.vertical, 6)
            .lifted(Radius.inner, fill: .brand, shadow: .clear)
            .opacity(configuration.isPressed ? 0.85 : (isEnabled ? 1 : 0.4))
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
    @Environment(\.roomy) private var roomy

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 18) {
            Text(item.date.formatted(.dateTime.hour().minute()))
                .font(.mono(12))
                .foregroundStyle(Color.faint)
                .frame(width: 70, alignment: .leading)
            VStack(alignment: .leading, spacing: 4) {
                if showOriginal, let raw = item.raw {
                    Text("You said").font(.app(12, .semibold)).foregroundStyle(Color.soft)
                    Text(Edits.marked(raw, against: item.text)).font(.app(roomy ? 16 : 14)).foregroundStyle(Color.soft).lineSpacing(3)
                } else {
                    Text(item.text).font(.app(roomy ? 16 : 14)).lineSpacing(3).lineLimit(4)
                }
            }
            .textSelection(.enabled)
            .frame(maxWidth: 740, alignment: .leading) // longer lines are hard to read
            .frame(maxWidth: .infinity, alignment: .leading)
            HStack(spacing: 2) {
                action(copied ? "check" : "copy", copied ? "Copied" : "Copy") {
                    Paster.copy(showOriginal ? (item.raw ?? item.text) : item.text)
                    copied = true
                    DispatchQueue.main.asyncAfter(deadline: .now() + 1.2) { copied = false }
                }
                if item.raw != nil {
                    action("undo", showOriginal ? "Show cleaned-up text" : "Show what you said") {
                        showOriginal.toggle()
                    }
                }
                action("trash", "Delete") { app.deleteHistory(item) }
            }
            .opacity(hover || showOriginal || copied ? 1 : 0)
        }
        .padding(.vertical, roomy ? 20 : 16)
        .background(RowHighlight(on: hover))
        .onHover { hover = $0 }
    }

    private func action(_ icon: String, _ help: String, _ run: @escaping () -> Void) -> some View {
        IconButton(icon, help, action: run)
    }
}

// MARK: - Style

struct StylePage: View {
    @EnvironmentObject var app: AppState
    @AppStorage(Prefs.style) private var style = WritingStyle.clean.rawValue
    @AppStorage(Prefs.cleanup) private var cleanupRaw = Prefs.currentCleanup.rawValue
    /// Every row of tiles spans the page, so all their outer edges line up.
    static func columns(_ n: Int) -> [GridItem] {
        Array(repeating: GridItem(.flexible(), spacing: 12), count: n)
    }

    private var polish: Bool { cleanupRaw != Cleanup.none.rawValue }

    @Environment(\.roomy) private var roomy

    var body: some View {
        VStack(alignment: .leading, spacing: roomy ? 52 : 40) {
            PageHeader("Style").padding(.bottom, -22)

            PageSection("Clean-up", info: "How much Sotto rewrites what you said. Runs on Groq when that's your engine, otherwise on Apple Intelligence on this Mac. Each dictation keeps what you said, so you can undo the edit from History.") {
                LazyVGrid(columns: Self.columns(3), spacing: 12) {
                    ForEach(Cleanup.allCases) { level in
                        CleanupTile(level: level, selected: cleanupRaw == level.rawValue) {
                            cleanupRaw = level.rawValue
                        }
                    }
                }
            }

            Group {
                PageSection("Voice") {
                    LazyVGrid(columns: Self.columns(5), spacing: 12) {
                        ForEach(WritingStyle.allCases) { s in
                            StyleTile(style: s, selected: style == s.rawValue) { style = s.rawValue }
                        }
                    }
                }
                PerAppStyles()
            }
            .disabled(!polish)
            .opacity(polish ? 1 : 0.4)
        }
    }
}

private struct CleanupTile: View {
    let level: Cleanup
    let selected: Bool
    let action: () -> Void
    @Environment(\.roomy) private var roomy

    var body: some View {
        Button(action: action) {
            VStack(alignment: .leading, spacing: 6) {
                Text(level.title).font(.app(16, .semibold))
                Spacer(minLength: 10)
                Text(level.example)
                    .font(.app(12))
                    .foregroundStyle(selected ? Color.text : Color.soft)
                    .lineLimit(2)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .padding(roomy ? 18 : 14)
            .frame(maxWidth: .infinity, minHeight: roomy ? 136 : 104, alignment: .topLeading)
            .choice(selected: selected, fill: .card)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .help(level.summary)
        .animation(.spring(duration: 0.25), value: selected)
    }
}

private struct StyleTile: View {
    let style: WritingStyle
    let selected: Bool
    let action: () -> Void
    @Environment(\.roomy) private var roomy

    var body: some View {
        Button(action: action) {
            VStack(alignment: .leading, spacing: 0) {
                Icon(style.icon, size: 22, filled: selected).foregroundStyle(selected ? Color.accent : Color.text)
                Spacer()
                Text(style.title)
                    .font(.app(16, .medium))
            }
            .padding(roomy ? 18 : 14)
            .frame(maxWidth: .infinity, minHeight: roomy ? 136 : 104, alignment: .leading)
            .choice(selected: selected, fill: .card)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .help(style.instruction)
        .animation(.spring(duration: 0.25), value: selected)
    }
}

// MARK: - Dictionary

struct DictionaryPage: View {
    @EnvironmentObject var app: AppState
    @State private var draft: WordDraft?
    @State private var query = ""

    private var entries: [WordEntry] {
        let q = query.trimmingCharacters(in: .whitespaces)
        return q.isEmpty ? app.dictionary : app.dictionary.filter {
            $0.word.localizedCaseInsensitiveContains(q) || ($0.heardAs?.localizedCaseInsensitiveContains(q) ?? false)
        }
    }

    var body: some View {
        ListPage(title: "Dictionary", query: $query, addTitle: "Add word", add: { draft = WordDraft() }) {
            if app.dictionary.isEmpty {
                Starters("Teach Sotto your words") {
                    StarterTile(icon: "person", title: "Your name", detail: NSFullUserName()) {
                        draft = WordDraft(word: NSFullUserName())
                    }
                    StarterTile(icon: "building", title: "A company or product", detail: "Spelled your way, every time") {
                        draft = WordDraft()
                    }
                    StarterTile(icon: "correct", title: "Fix a misspelling", detail: "“sarah” → Sara") {
                        draft = WordDraft(correct: true)
                    }
                }
            } else if entries.isEmpty {
                NoMatches(query: query)
            } else {
                ListBox {
                    ForEach(entries) { entry in
                        ListRow(remove: { app.dictionary.removeAll { $0.id == entry.id } }) {
                            if let heard = entry.heardAs, !heard.isEmpty {
                                Becomes(from: heard, to: entry.word)
                            } else {
                                Text(entry.word)
                            }
                        }
                    }
                }
            }
        }
        .sheet(item: $draft) { AddWordSheet($0).environmentObject(app) }
    }
}

/// What the "Add to dictionary" dialog opens with.
private struct WordDraft: Identifiable {
    let id = UUID()
    var word = ""
    var correct = false
}

private struct AddWordSheet: View {
    @EnvironmentObject var app: AppState
    @Environment(\.dismiss) private var dismiss
    @State private var correct: Bool
    @State private var word: String
    @State private var heardAs = ""

    init(_ draft: WordDraft) {
        _word = State(initialValue: draft.word)
        _correct = State(initialValue: draft.correct)
    }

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
    @State private var draft: SnippetDraft?
    @State private var query = ""

    private var snippets: [Snippet] {
        let q = query.trimmingCharacters(in: .whitespaces)
        return q.isEmpty ? app.snippets : app.snippets.filter {
            $0.trigger.localizedCaseInsensitiveContains(q) || $0.text.localizedCaseInsensitiveContains(q)
        }
    }

    var body: some View {
        ListPage(title: "Snippets", query: $query, addTitle: "Add snippet", add: { draft = SnippetDraft() }) {
            if app.snippets.isEmpty {
                Starters("Say a little, get a lot") {
                    StarterTile(icon: "mail", title: "“my email”", detail: "Your email address") {
                        draft = SnippetDraft(trigger: "my email")
                    }
                    StarterTile(icon: "place", title: "“my address”", detail: "Street and city") {
                        draft = SnippetDraft(trigger: "my address")
                    }
                    StarterTile(icon: "signature", title: "“sign off”", detail: "How you end a message") {
                        draft = SnippetDraft(trigger: "sign off")
                    }
                }
            } else if snippets.isEmpty {
                NoMatches(query: query)
            } else {
                ListBox {
                    ForEach(snippets) { snippet in
                        ListRow(remove: { app.snippets.removeAll { $0.id == snippet.id } }) {
                            Becomes(from: snippet.trigger, to: snippet.text.replacingOccurrences(of: "\n", with: " "))
                        }
                    }
                }
            }
        }
        .sheet(item: $draft) { AddSnippetSheet($0).environmentObject(app) }
    }
}

/// What the "Add snippet" dialog opens with.
private struct SnippetDraft: Identifiable {
    let id = UUID()
    var trigger = ""
}

private struct AddSnippetSheet: View {
    @EnvironmentObject var app: AppState
    @Environment(\.dismiss) private var dismiss
    @State private var trigger: String
    @State private var text = ""
    @FocusState private var writing: Bool

    init(_ draft: SnippetDraft) { _trigger = State(initialValue: draft.trigger) }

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
                .focused($writing)
        }
        .onAppear { writing = !trigger.isEmpty } // the trigger is already filled in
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

/// "What you say → what Sotto writes."
private struct Becomes: View {
    let from: String
    let to: String
    var body: some View {
        HStack(spacing: 10) {
            Text(from).foregroundStyle(Color.soft)
            Icon("becomes", size: 13).foregroundStyle(Color.accent)
            Text(to)
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(from) becomes \(to)")
    }
}

/// Title with search and add beside it, then the list, at a comfortable width.
private struct ListPage<Content: View>: View {
    let title: String
    @Binding var query: String
    let addTitle: String
    let add: () -> Void
    @ViewBuilder var content: Content

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            PageHeader(title) {
                SearchControl(query: $query)
                IconButton("add", addTitle, kind: .main, action: add)
            }
            content
        }
    }
}

private struct ListRow<Label: View>: View {
    let remove: () -> Void
    @ViewBuilder var label: Label
    @State private var hover = false
    @Environment(\.roomy) private var roomy

    var body: some View {
        HStack(spacing: 12) {
            label
                .font(.app(roomy ? 16 : 14))
                .lineLimit(1)
                .truncationMode(.tail)
                .frame(maxWidth: .infinity, alignment: .leading)
            IconButton("trash", "Remove", action: remove).opacity(hover ? 1 : 0)
        }
        .frame(minHeight: roomy ? 64 : 54)
        .background(RowHighlight(on: hover))
        .onHover { hover = $0 }
    }
}

private struct NoMatches: View {
    let query: String
    var body: some View {
        VStack(spacing: 14) {
            Icon("search", size: 34).foregroundStyle(Color.faint)
            Text("Nothing matches “\(query.trimmed)”").font(.app(14)).foregroundStyle(Color.soft)
        }
        .frame(maxWidth: .infinity, minHeight: 260)
        .accessibilityElement(children: .combine)
    }
}

/// An empty list: a few good first entries, one click away.
private struct Starters<Tiles: View>: View {
    let title: String
    @ViewBuilder var tiles: Tiles

    init(_ title: String, @ViewBuilder tiles: () -> Tiles) {
        self.title = title
        self.tiles = tiles()
    }

    var body: some View {
        PageSection(title) {
            LazyVGrid(columns: StylePage.columns(3), spacing: 12) { tiles }
        }
    }
}

private struct StarterTile: View {
    let icon: String
    let title: String
    let detail: String
    let action: () -> Void
    @State private var hover = false
    @Environment(\.roomy) private var roomy

    var body: some View {
        Button(action: action) {
            VStack(alignment: .leading, spacing: 0) {
                HStack(alignment: .top) {
                    Icon(icon, size: 22)
                    Spacer()
                    Icon("add", size: 16).foregroundStyle(hover ? Color.text : Color.faint)
                }
                Spacer(minLength: 16)
                Text(title).font(.app(16, .semibold))
                Text(detail).font(.app(13)).foregroundStyle(Color.soft).padding(.top, 2)
            }
            .lineLimit(1)
            .padding(roomy ? 22 : 18)
            .frame(maxWidth: .infinity, minHeight: roomy ? 164 : 132, alignment: .leading)
            .lifted()
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .onHover { hover = $0 }
        .animation(.easeOut(duration: 0.15), value: hover)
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
            Text(title).font(.app(16, .semibold))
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
        .foregroundStyle(Color.text)
        .background(Color.sheet)
        .tint(Color.accent)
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

// MARK: - Setup

struct SetupPage: View {
    @EnvironmentObject var app: AppState
    @State private var pickingLanguages = false

    var body: some View {
        VStack(alignment: .leading, spacing: 18) {
            PageHeader("Setup")

            ListBox {
                step(1, done: app.languagesConfirmed, title: "Languages you speak",
                     info: "Sotto listens only for these, so your words never come out in a language you don't use. English is ticked; add any others.") {
                    Button("Choose") { pickingLanguages = true }.buttonStyle(BrandButtonStyle())
                }
                step(2, done: app.engineReady, title: "Speech engine",
                     info: "Turns your voice into text. “On this Mac” is free and needs no account. You can switch any time on the Speech page.") {
                    EngineStepAction()
                }
                step(3, done: app.micGranted, title: "Microphone",
                     info: "Sotto only listens while you hold the talk key.") {
                    Button("Allow") { app.requestMicrophone() }.buttonStyle(BrandButtonStyle())
                }
                step(4, done: app.accessibilityGranted, title: "Accessibility",
                     info: "Lets Sotto notice the talk key from any app and paste text where your cursor is.") {
                    Button("Allow") { Permissions.requestAccessibility() }.buttonStyle(BrandButtonStyle())
                }
                if app.shortcut.mods.contains(.fn) {
                    step(5, done: app.fnReady, title: "fn key",
                         info: "In Keyboard settings, set “Press 🌐 key to” to “Do Nothing”, so fn doesn't open emoji or dictation. Or pick another talk key in Settings.") {
                        HStack(spacing: 8) {
                            Button("Open") { Permissions.openKeyboardSettings() }
                            Button("Done") { app.fnReady = true }.buttonStyle(BrandButtonStyle())
                        }
                    }
                }
            }

            if app.isReady {
                HStack(spacing: 6) {
                    Text("Hold")
                    ForEach(app.shortcut.parts, id: \.self) { Keycap(label: $0) }
                    Text("anywhere to talk.")
                }
                .font(.app(14))
                .foregroundStyle(Color.soft)
                .padding(.top, 14)
            }
        }
        .sheet(isPresented: $pickingLanguages) { LanguagePicker().environmentObject(app) }
    }

    private func step<Action: View>(_ n: Int, done: Bool, title: String, info: String,
                                    @ViewBuilder action: () -> Action) -> some View {
        HStack(spacing: 14) {
            ZStack {
                if done {
                    Icon("check", size: 22).foregroundStyle(Color.accent)
                } else {
                    Color.clear.sunken(11)
                    Text("\(n)")
                        .font(.app(12, .semibold))
                        .foregroundStyle(Color.soft)
                }
            }
            .frame(width: 22, height: 22)
            InfoLabel(title, info: info)
                .font(.app(14, done ? .regular : .medium))
                .foregroundStyle(done ? Color.soft : Color.text)
            Spacer()
            if !done { action() }
        }
        .frame(minHeight: 60)
    }
}

