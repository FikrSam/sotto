import AppKit
import Combine
import SwiftUI

/// Which page is open and whether the sidebar is collapsed. Shared by the
/// SwiftUI content and the AppKit toolbar.
@MainActor
final class WindowModel: ObservableObject {
    static let shared = WindowModel()
    @Published var page: Page = .dashboard
    @Published var collapsed = UserDefaults.standard.bool(forKey: "sidebarCollapsed") {
        didSet { UserDefaults.standard.set(collapsed, forKey: "sidebarCollapsed") }
    }

    func toggleSidebar() { collapsed.toggle() }
}

@MainActor
final class MainWindowController: NSObject, NSWindowDelegate, NSToolbarDelegate {
    static let shared = MainWindowController()
    private var window: NSWindow?
    private var observers = Set<AnyCancellable>()
    private static let sidebarItem = NSToolbarItem.Identifier("sotto.sidebar")

    func show() {
        if window == nil {
            let host = NSHostingController(rootView: MainView().environmentObject(AppState.shared))
            host.sizingOptions = []
            let w = NSWindow(contentViewController: host)
            w.title = "Sotto"
            w.styleMask = [.titled, .closable, .miniaturizable, .resizable, .fullSizeContentView]
            w.titlebarAppearsTransparent = true
            w.titleVisibility = .hidden
            w.isOpaque = false
            w.backgroundColor = .clear
            w.isReleasedWhenClosed = false
            w.contentMinSize = NSSize(width: 860, height: 620)
            w.setContentSize(NSSize(width: 1000, height: 760))
            w.center()
            w.setFrameAutosaveName("SottoMainWindow")
            w.delegate = self

            // A unified toolbar gives a taller title bar, with the sidebar
            // button right after the traffic lights.
            let toolbar = NSToolbar(identifier: "SottoToolbar")
            toolbar.delegate = self
            toolbar.displayMode = .iconOnly
            toolbar.allowsUserCustomization = false
            w.toolbar = toolbar
            w.toolbarStyle = .unified
            w.titlebarSeparatorStyle = .none

            // When the sidebar is hidden, the page title moves into the title bar.
            let model = WindowModel.shared
            model.$collapsed.combineLatest(model.$page)
                .sink { [weak w] collapsed, page in
                    w?.title = page.title
                    w?.titleVisibility = collapsed ? .visible : .hidden
                }
                .store(in: &observers)
            window = w
        }
        NSApp.setActivationPolicy(.regular) // Dock icon while the window is open
        window?.makeKeyAndOrderFront(nil)
        NSApp.activate(ignoringOtherApps: true)
    }

    func windowWillClose(_ notification: Notification) {
        NSApp.setActivationPolicy(.accessory)
    }

    @objc private func toggleSidebar() {
        WindowModel.shared.toggleSidebar()
    }

    func toolbarDefaultItemIdentifiers(_ toolbar: NSToolbar) -> [NSToolbarItem.Identifier] {
        [Self.sidebarItem, .flexibleSpace]
    }

    func toolbarAllowedItemIdentifiers(_ toolbar: NSToolbar) -> [NSToolbarItem.Identifier] {
        [Self.sidebarItem, .flexibleSpace]
    }

    func toolbar(_ toolbar: NSToolbar, itemForItemIdentifier id: NSToolbarItem.Identifier,
                 willBeInsertedIntoToolbar flag: Bool) -> NSToolbarItem? {
        guard id == Self.sidebarItem else { return nil }
        let item = NSToolbarItem(itemIdentifier: id)
        item.image = NSImage(systemSymbolName: "sidebar.left", accessibilityDescription: "Toggle sidebar")
        item.label = "Sidebar"
        item.toolTip = "Show or hide the sidebar (⌃⌘S)"
        item.isBordered = true
        item.isNavigational = true // sits before the title
        item.target = self
        item.action = #selector(toggleSidebar)
        return item
    }
}

// MARK: - Shell

enum Page: String, CaseIterable, Identifiable {
    case dashboard, history, style, words, speech, setup, settings
    var id: String { rawValue }

    var title: String {
        switch self {
        case .dashboard: return "Today"
        case .history: return "History"
        case .style: return "Style"
        case .words: return "Words"
        case .speech: return "Speech"
        case .setup: return "Setup"
        case .settings: return "Settings"
        }
    }

    /// Solar icon name.
    var icon: String {
        switch self {
        case .dashboard: return "sunrise"
        case .history: return "history"
        case .style: return "pen-new-round"
        case .words: return "book-bookmark"
        case .speech: return "microphone-3"
        case .setup: return "checklist-minimalistic"
        case .settings: return "settings"
        }
    }
}

struct MainView: View {
    @EnvironmentObject var app: AppState
    @ObservedObject private var model = WindowModel.shared

    var body: some View {
        HStack(spacing: 0) {
            if !model.collapsed {
                Sidebar(page: $model.page)
                    .frame(width: 224)
                    .transition(.move(edge: .leading).combined(with: .opacity))
            }

            ScrollView {
                Group {
                    switch model.page {
                    case .dashboard: DashboardPage(page: $model.page)
                    case .history: HistoryPage()
                    case .style: StylePage()
                    case .words: WordsPage()
                    case .speech: SpeechPage()
                    case .setup: SetupPage()
                    case .settings: SettingsPage()
                    }
                }
                .padding(.horizontal, 36)
                .padding(.bottom, 36)
                .frame(maxWidth: 860, alignment: .topLeading)
                .frame(maxWidth: .infinity, alignment: .top)
            }
            .scrollIndicators(.automatic)
        }
        .animation(.spring(duration: 0.32, bounce: 0.08), value: model.collapsed)
        .background(Color.wash)
        .background(VisualEffect().ignoresSafeArea())
        .background {
            Button("Toggle sidebar") { model.toggleSidebar() }
                .keyboardShortcut("s", modifiers: [.control, .command])
                .opacity(0)
                .allowsHitTesting(false)
        }
        .ignoresSafeArea()
        .onAppear {
            // `open Sotto.app --args -page style` opens straight to a page.
            if let p = Page(rawValue: UserDefaults.standard.string(forKey: "page") ?? "") {
                model.page = p
            } else if !app.isReady {
                model.page = .setup
            }
        }
    }
}

private struct Sidebar: View {
    @EnvironmentObject var app: AppState
    @Binding var page: Page

    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            HStack(spacing: 9) {
                SottoMarkShape()
                    .fill(Color.brand)
                    .frame(width: 22, height: 20)
                Text("Sotto")
                    .font(.system(size: 21, weight: .semibold))
            }
            .padding(.leading, 12)
            .padding(.bottom, 22)

            ForEach([Page.dashboard, .history, .style, .words, .speech]) { item($0) }
            Spacer()
            StatusBlock(page: $page)
                .padding(.bottom, 8)
            item(.settings)
        }
        .padding(.horizontal, 12)
        .padding(.top, 64)
        .padding(.bottom, 16)
    }

    private func item(_ p: Page) -> some View {
        SidebarItem(page: p, selected: page == p) { page = p }
    }
}

private struct SidebarItem: View {
    let page: Page
    let selected: Bool
    let action: () -> Void
    @State private var hover = false

    var body: some View {
        Button(action: action) {
            HStack(spacing: 11) {
                Group {
                    if page == .dashboard {
                        // Today is home: it wears the logo.
                        SottoMarkShape().fill(.foreground).frame(width: 17, height: 15)
                    } else {
                        Icon(page.icon, size: 18)
                    }
                }
                .frame(width: 20)
                Text(page.title)
                    .font(.system(size: 14, weight: selected ? .semibold : .regular))
                Spacer()
                // The selected page gets the logo's full stop.
                Circle()
                    .fill(Color.brand)
                    .frame(width: 6, height: 6)
                    .opacity(selected ? 1 : 0)
                    .scaleEffect(selected ? 1 : 0.3)
            }
            .foregroundStyle(selected ? .primary : .secondary)
            .padding(.horizontal, 12)
            .frame(height: 36)
            .background(RoundedRectangle(cornerRadius: Radius.inner)
                .fill(Color.primary.opacity(hover && !selected ? 0.05 : 0)))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .onHover { hover = $0 }
        .animation(.spring(duration: 0.25), value: selected)
    }
}

/// Live status at the bottom of the sidebar. Doubles as the way into setup.
private struct StatusBlock: View {
    @EnvironmentObject var app: AppState
    @Binding var page: Page

    var body: some View {
        Button { if !app.isReady { page = .setup } } label: {
            VStack(alignment: .leading, spacing: 10) {
                HStack {
                    Text(title).font(.system(size: 13, weight: .semibold))
                    Spacer()
                    if app.isReady {
                        Keycap(label: app.talkKey.label, size: 11)
                    } else {
                        Text("\(app.setupTotal - app.setupRemaining) of \(app.setupTotal)")
                            .font(.system(size: 11.5, weight: .medium))
                            .foregroundStyle(.secondary)
                            .monospacedDigit()
                    }
                }
                if !app.isReady {
                    // One bar per step, in the logo's shape. Filled when done.
                    HStack(spacing: 4) {
                        ForEach(0..<app.setupTotal, id: \.self) { i in
                            Capsule()
                                .fill(i < app.setupTotal - app.setupRemaining
                                      ? Color.brand : Color.primary.opacity(0.12))
                                .frame(height: 4)
                        }
                    }
                } else {
                    Text(subtitle).font(.system(size: 11.5)).foregroundStyle(.secondary)
                }
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 12)
            .background(RoundedRectangle(cornerRadius: Radius.container).fill(Color.card))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .animation(.spring(duration: 0.3), value: app.setupRemaining)
    }

    private var title: String {
        guard app.isReady else { return "Finish setup" }
        switch app.phase {
        case .recording: return "Listening…"
        case .transcribing: return "Writing…"
        default: return "Ready"
        }
    }

    private var subtitle: String {
        switch app.phase {
        case .recording, .transcribing: return "Release to paste"
        default: return "Hold to talk"
        }
    }
}

struct VisualEffect: NSViewRepresentable {
    func makeNSView(context: Context) -> NSVisualEffectView {
        let view = NSVisualEffectView()
        view.material = .underWindowBackground
        view.blendingMode = .behindWindow
        view.state = .active
        return view
    }
    func updateNSView(_ view: NSVisualEffectView, context: Context) {}
}

// MARK: - Shape

/// Corner radii. Containers match macOS's own window corners (16pt, as
/// NSWindow reports it), drawn as plain circular arcs rather than squircles.
enum Radius {
    static let container: CGFloat = 16
    static let inner: CGFloat = 8
}

// MARK: - Palette

extension Color {
    private static func adaptive(dark: NSColor, light: NSColor) -> Color {
        Color(nsColor: NSColor(name: nil) { appearance in
            appearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua ? dark : light
        })
    }

    /// Cream in dark mode, ink in light mode: the logo's two colours.
    static let brand = adaptive(dark: NSColor(red: 0.957, green: 0.937, blue: 0.902, alpha: 1),
                                light: NSColor(red: 0.082, green: 0.086, blue: 0.102, alpha: 1))
    /// Text on top of `brand`.
    static let onBrand = adaptive(dark: NSColor(red: 0.082, green: 0.086, blue: 0.102, alpha: 1),
                                  light: NSColor(red: 0.957, green: 0.937, blue: 0.902, alpha: 1))
    /// Warm tint over the frosted window.
    static let wash = adaptive(dark: NSColor(red: 0.10, green: 0.094, blue: 0.086, alpha: 0.62),
                               light: NSColor(red: 0.957, green: 0.937, blue: 0.902, alpha: 0.7))
    /// Soft glass panel.
    static let card = adaptive(dark: NSColor(red: 1, green: 0.97, blue: 0.92, alpha: 0.075),
                               light: NSColor(white: 1, alpha: 0.78))
    /// A step up from `card`, for fields and chips that sit on a card.
    static let raised = adaptive(dark: NSColor(red: 1, green: 0.97, blue: 0.92, alpha: 0.07),
                                 light: NSColor(red: 0.082, green: 0.086, blue: 0.102, alpha: 0.05))
    static let line = adaptive(dark: NSColor(white: 1, alpha: 0.07),
                               light: NSColor(red: 0.082, green: 0.086, blue: 0.102, alpha: 0.08))
}

// MARK: - Building blocks

struct PageHeader<Trailing: View>: View {
    let title: String
    let subtitle: String?
    let trailing: Trailing
    @ObservedObject private var model = WindowModel.shared

    init(_ title: String, subtitle: String? = nil, @ViewBuilder trailing: () -> Trailing) {
        self.title = title
        self.subtitle = subtitle
        self.trailing = trailing()
    }

    var body: some View {
        HStack(alignment: .lastTextBaseline) {
            if !model.collapsed {
                VStack(alignment: .leading, spacing: 4) {
                    Text(title).font(.system(size: 32, weight: .semibold))
                    if let subtitle {
                        Text(subtitle).font(.system(size: 14)).foregroundStyle(.secondary)
                    }
                }
            }
            Spacer()
            trailing
        }
        .padding(.top, model.collapsed ? 64 : 62)
        .padding(.bottom, model.collapsed ? 10 : 26)
    }
}

extension PageHeader where Trailing == EmptyView {
    init(_ title: String, subtitle: String? = nil) {
        self.init(title, subtitle: subtitle) { EmptyView() }
    }
}

struct Card<Content: View>: View {
    var padding: CGFloat = 22
    @ViewBuilder var content: Content

    var body: some View {
        content
            .padding(padding)
            .frame(maxWidth: .infinity, alignment: .topLeading)
            .background(RoundedRectangle(cornerRadius: Radius.container).fill(Color.card))
    }
}

/// Small sentence-case heading for a card or section.
struct CardLabel: View {
    let text: String
    var info: String? = nil
    init(_ text: String, info: String? = nil) {
        self.text = text
        self.info = info
    }
    var body: some View {
        HStack(spacing: 6) {
            Text(text)
                .font(.system(size: 13, weight: .medium))
                .foregroundStyle(.secondary)
            if let info { InfoTip(info) }
        }
    }
}

/// A row inside a settings card.
struct CardRow<Trailing: View>: View {
    let title: String
    var info: String? = nil
    @ViewBuilder var trailing: Trailing

    var body: some View {
        HStack {
            if let info { InfoLabel(title, info: info) } else { Text(title) }
            Spacer()
            trailing
        }
        .font(.system(size: 14))
        .frame(minHeight: 42)
    }
}

struct RowDivider: View {
    var body: some View {
        Rectangle().fill(Color.line).frame(height: 1)
    }
}

/// A small ⓘ that shows a note on hover.
struct InfoTip: View {
    let text: String
    @State private var shown = false
    @State private var pending: Task<Void, Never>?

    init(_ text: String) { self.text = text }

    var body: some View {
        Icon("info-circle", size: 13)
            .foregroundStyle(.tertiary)
            .contentShape(Rectangle())
            .onHover { inside in
                pending?.cancel()
                if inside {
                    pending = Task {
                        try? await Task.sleep(for: .milliseconds(250))
                        if !Task.isCancelled { shown = true }
                    }
                } else {
                    shown = false
                }
            }
            .popover(isPresented: $shown, arrowEdge: .bottom) {
                Text(text)
                    .font(.callout)
                    .frame(width: 240, alignment: .leading)
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(12)
            }
            .accessibilityLabel(text)
    }
}

struct InfoLabel: View {
    let title: String
    let info: String
    init(_ title: String, info: String) {
        self.title = title
        self.info = info
    }
    var body: some View {
        HStack(spacing: 6) {
            Text(title)
            InfoTip(info)
        }
    }
}

struct Keycap: View {
    let label: String
    var size: CGFloat = 13
    var body: some View {
        Text(label)
            .font(.system(size: size, weight: .semibold, design: .rounded))
            .padding(.horizontal, size * 0.65)
            .padding(.vertical, size * 0.25)
            .background(RoundedRectangle(cornerRadius: size * 0.35)
                .fill(Color.primary.opacity(0.1)))
            .overlay(alignment: .bottom) { // a little key depth
                RoundedRectangle(cornerRadius: size * 0.35)
                    .fill(Color.primary.opacity(0.12))
                    .frame(height: 1.5)
                    .padding(.horizontal, size * 0.3)
            }
    }
}

/// Wraps children onto new lines, for word chips.
struct FlowLayout: Layout {
    var spacing: CGFloat = 8

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let width = proposal.width ?? .infinity
        var x: CGFloat = 0, y: CGFloat = 0, rowHeight: CGFloat = 0, widest: CGFloat = 0
        for view in subviews {
            let size = view.sizeThatFits(.unspecified)
            if x > 0, x + size.width > width {
                x = 0
                y += rowHeight + spacing
                rowHeight = 0
            }
            x += size.width + spacing
            widest = max(widest, x - spacing)
            rowHeight = max(rowHeight, size.height)
        }
        return CGSize(width: proposal.width ?? widest, height: y + rowHeight)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        var x: CGFloat = 0, y: CGFloat = 0, rowHeight: CGFloat = 0
        for view in subviews {
            let size = view.sizeThatFits(.unspecified)
            if x > 0, x + size.width > bounds.width {
                x = 0
                y += rowHeight + spacing
                rowHeight = 0
            }
            view.place(at: CGPoint(x: bounds.minX + x, y: bounds.minY + y), proposal: ProposedViewSize(size))
            x += size.width + spacing
            rowHeight = max(rowHeight, size.height)
        }
    }
}
