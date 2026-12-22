import SwiftUI

/// Pick the languages you speak. Used on the Setup page and in Settings.
struct LanguagePicker: View {
    @EnvironmentObject var app: AppState
    @Environment(\.dismiss) private var dismiss
    @State private var picked = Languages.chosen
    @State private var search = ""

    private var matches: [(code: String, name: String)] {
        let q = search.trimmingCharacters(in: .whitespaces).lowercased()
        return q.isEmpty ? Languages.all : Languages.all.filter { $0.name.lowercased().contains(q) }
    }

    var body: some View {
        DialogShell(title: "Languages you speak", confirm: "Save", canConfirm: !picked.isEmpty, confirmAction: save) {
            Text("Sotto listens only for these, so your words never come out in a language you don't use.")
                .font(.app(13))
                .foregroundStyle(Color.soft)
                .fixedSize(horizontal: false, vertical: true)

            FlowLayout(spacing: 6) {
                ForEach(Array(picked.enumerated()), id: \.element) { index, code in
                    Chip(name: Languages.name(code), main: index == 0, removable: picked.count > 1,
                         makeMain: { withAnimation(.snappy(duration: 0.2)) { makeMain(code) } },
                         remove: { withAnimation(.snappy(duration: 0.2)) { toggle(code) } })
                }
            }
            InfoLabel("The first is your main language", info: "Apple's built-in engine listens in your main language only. Parakeet, Whisper and the cloud engines choose among all of these. Click a language to make it your main one.")
                .font(.app(12))
                .foregroundStyle(Color.soft)

            DialogField(prompt: "Search languages", text: $search)

            ScrollView {
                LazyVStack(spacing: 0) {
                    ForEach(matches, id: \.code) { language in
                        Row(name: language.name, on: picked.contains(language.code),
                            locked: picked == [language.code]) {
                            withAnimation(.snappy(duration: 0.2)) { toggle(language.code) }
                        }
                    }
                }
                .padding(4)
            }
            .frame(height: 230)
            .sunken(Radius.inner)
            .subtleScrollbars()
        }
    }

    private func toggle(_ code: String) {
        if let i = picked.firstIndex(of: code) {
            if picked.count > 1 { picked.remove(at: i) }
        } else {
            picked.append(code)
        }
    }

    private func makeMain(_ code: String) {
        guard let i = picked.firstIndex(of: code), i > 0 else { return }
        picked.remove(at: i)
        picked.insert(code, at: 0)
    }

    private func save() {
        app.setLanguages(picked)
        dismiss()
    }

    private struct Chip: View {
        let name: String
        let main: Bool
        let removable: Bool
        let makeMain: () -> Void
        let remove: () -> Void

        var body: some View {
            HStack(spacing: 6) {
                Button(action: makeMain) {
                    HStack(spacing: 5) {
                        Text(name)
                        if main { Text("Main").opacity(0.6) }
                    }
                }
                .buttonStyle(.plain)
                .help(main ? "Your main language" : "Make \(name) your main language")
                if removable {
                    Button(action: remove) { Icon("close", size: 12) }
                        .buttonStyle(.plain)
                        .opacity(0.6)
                        .accessibilityLabel("Remove \(name)")
                }
            }
            .font(.app(12, .medium))
            .padding(.leading, 10)
            .padding(.trailing, removable ? 7 : 10)
            .frame(height: 26)
            .foregroundStyle(main ? Color.onBrand : Color.text)
            .background(Capsule().fill(main ? Color.brand : Color.well))
        }
    }

    private struct Row: View {
        let name: String
        let on: Bool
        let locked: Bool
        let action: () -> Void
        @State private var hovering = false

        var body: some View {
            Button(action: action) {
                HStack {
                    Text(name).font(.app(13))
                    Spacer()
                    if on { Image(systemName: "checkmark").font(.system(size: 12, weight: .semibold)).foregroundStyle(Color.accent) }
                }
                .padding(.horizontal, 10)
                .frame(height: 32)
                .background(RoundedRectangle(cornerRadius: 6, style: .circular)
                    .fill(hovering ? Color.primary.opacity(0.06) : .clear))
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .disabled(locked)
            .onHover { hovering = $0 }
            .accessibilityAddTraits(on ? .isSelected : [])
        }
    }
}

/// "English and Amharic ⌄": opens the picker.
struct LanguagesButton: View {
    @EnvironmentObject var app: AppState
    @State private var picking = false

    var body: some View {
        Button { picking = true } label: {
            HStack(spacing: 6) {
                Text(Languages.summary(app.languages))
                    .lineLimit(1)
                    .truncationMode(.tail)
                Image(systemName: "chevron.up.chevron.down").font(.system(size: 9, weight: .semibold)).opacity(0.6)
            }
            .font(.app(13, .medium))
            .padding(.horizontal, 10)
            .frame(height: 28)
            .frame(maxWidth: 240)
            .background(RoundedRectangle(cornerRadius: Radius.inner, style: .circular).fill(Color.well))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .sheet(isPresented: $picking) { LanguagePicker().environmentObject(app) }
    }
}
