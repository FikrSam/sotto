import SwiftUI

/// Which of your words made it into the finished text.
enum Edits {
    /// One flag per word of `raw`. A rewrite that shares little with what you
    /// said (a voice command, say) counts as all kept, since striking out
    /// nearly everything would tell you nothing.
    static func kept(_ raw: [String], in text: [String]) -> [Bool] {
        let pairs = matches(raw, text)
        guard Double(pairs.count) >= Double(raw.count) * 0.4 else { return raw.map { _ in true } }
        let found = Set(pairs.map(\.said))
        return raw.indices.map { found.contains($0) || bare(raw[$0]).isEmpty } // empty: only punctuation
    }

    /// Words that survived, by their place in each text (longest common subsequence).
    static func matches(_ raw: [String], _ text: [String]) -> [(said: Int, wrote: Int)] {
        let a = raw.map(bare), b = text.map(bare)
        guard !a.isEmpty, !b.isEmpty, a.count * b.count <= 1_000_000 else { return [] }
        var best = Array(repeating: Array(repeating: 0, count: b.count + 1), count: a.count + 1)
        for i in a.indices.reversed() {
            for j in b.indices.reversed() {
                best[i][j] = a[i] == b[j] ? best[i + 1][j + 1] + 1 : max(best[i + 1][j], best[i][j + 1])
            }
        }
        var pairs: [(said: Int, wrote: Int)] = [], i = 0, j = 0
        while i < a.count, j < b.count {
            if a[i] == b[j] { pairs.append((i, j)); i += 1; j += 1 }
            else if best[i + 1][j] >= best[i][j + 1] { i += 1 }
            else { j += 1 }
        }
        return pairs
    }

    /// One word on its way from what you said to what Sotto wrote.
    struct Piece: Identifiable, Equatable {
        let id: Int
        let said: String? // nil: added by Sotto
        let wrote: String? // nil: dropped
    }

    /// Both texts as one list of words, in reading order.
    static func pieces(_ raw: String, _ text: String) -> [Piece] {
        let a = raw.split(whereSeparator: \.isWhitespace).map(String.init)
        let b = text.split(whereSeparator: \.isWhitespace).map(String.init)
        var out: [Piece] = [], i = 0, j = 0
        func add(_ said: String?, _ wrote: String?) { out.append(Piece(id: out.count, said: said, wrote: wrote)) }
        for pair in matches(a, b) + [(a.count, b.count)] {
            while i < pair.said { add(a[i], nil); i += 1 }
            while j < pair.wrote { add(nil, b[j]); j += 1 }
            if i < a.count, j < b.count { add(a[i], b[j]); i += 1; j += 1 }
        }
        return out
    }

    /// Capitals and punctuation aren't edits worth pointing out.
    private static func bare(_ word: String) -> String {
        word.lowercased().filter { $0.isLetter || $0.isNumber }
    }

    /// What you said, with the words Sotto dropped or replaced struck out.
    static func marked(_ raw: String, against text: String) -> AttributedString {
        let words = raw.split(whereSeparator: \.isWhitespace).map(String.init)
        let kept = kept(words, in: text.split(whereSeparator: \.isWhitespace).map(String.init))
        var out = AttributedString()
        for (i, word) in words.enumerated() {
            if i > 0 {
                var space = AttributedString(" ")
                if !kept[i], !kept[i - 1] { strike(&space) }
                out += space
            }
            var piece = AttributedString(word)
            if !kept[i] { strike(&piece) }
            out += piece
        }
        return out
    }

    private static func strike(_ s: inout AttributedString) {
        s.swiftUI.strikethroughStyle = .single
        s.swiftUI.foregroundColor = .faint
    }
}

/// What you said beside what Sotto wrote. Just the text when nothing changed.
struct BeforeAfter: View {
    let raw: String?
    let text: String
    var lines: Int? = nil
    @Environment(\.roomy) private var roomy

    var body: some View {
        if let raw {
            HStack(alignment: .top, spacing: roomy ? 48 : 32) {
                side("waveform", "You said") {
                    Text(Edits.marked(raw, against: text)).foregroundStyle(Color.soft)
                }
                side("clean", "Sotto wrote") { Text(text) }
            }
        } else {
            words { Text(text) }
        }
    }

    private func side(_ icon: String, _ title: String, @ViewBuilder _ content: () -> some View) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 6) {
                Icon(icon, size: 15)
                Text(title).font(.app(13, .medium))
            }
            .foregroundStyle(Color.soft)
            words(content)
        }
        .accessibilityElement(children: .combine)
    }

    private func words(@ViewBuilder _ content: () -> some View) -> some View {
        content()
            .font(.app(roomy ? 19 : 17))
            .lineSpacing(5)
            .lineLimit(lines)
            .textSelection(.enabled)
            .frame(maxWidth: 740, alignment: .leading)
            .frame(maxWidth: .infinity, alignment: .leading)
    }
}

/// Your newest dictation, at the top of Home.
struct LatestCard: View {
    @EnvironmentObject var app: AppState
    let item: HistoryItem
    @State private var hover = false
    @State private var copied = false
    @State private var open = false
    @Environment(\.roomy) private var roomy

    var body: some View {
        VStack(alignment: .leading, spacing: roomy ? 24 : 18) {
            BeforeAfter(raw: item.raw, text: item.text, lines: open ? nil : Self.lines)
            HStack(spacing: 4) {
                Text(when).font(.mono(12)).foregroundStyle(Color.faint)
                Spacer()
                if isLong {
                    IconButton("more", open ? "Show less" : "Show all") { open.toggle() }
                        .rotationEffect(.degrees(open ? 180 : 0))
                }
                IconButton("trash", "Delete") { app.deleteHistory(item) }.opacity(hover ? 1 : 0)
                IconButton(copied ? "tick" : "copy", copied ? "Copied" : "Copy", kind: .quiet) {
                    Paster.copy(item.text)
                    copied = true
                    DispatchQueue.main.asyncAfter(deadline: .now() + 1.2) { copied = false }
                }
            }
        }
        .padding(roomy ? 32 : 24)
        .lifted()
        .onHover { hover = $0 }
    }

    private static let lines = 7

    /// Might not fit in the closed card, by a careful guess at words per line.
    private var isLong: Bool {
        let words = max(item.words, item.raw?.split(whereSeparator: \.isWhitespace).count ?? 0)
        return words > Self.lines * (item.raw == nil ? 9 : 4) || item.text.filter(\.isNewline).count >= Self.lines
    }

    private var when: String {
        let time = item.date.formatted(.dateTime.hour().minute())
        if Calendar.current.isDateInToday(item.date) { return time }
        if Calendar.current.isDateInYesterday(item.date) { return "Yesterday, \(time)" }
        return item.date.formatted(.dateTime.month().day().hour().minute())
    }
}
