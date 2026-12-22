import AppKit
import Combine
import SwiftUI

/// Which page is open and whether the sidebar is collapsed. Shared by the
/// SwiftUI content and the AppKit toolbar.
@MainActor
final class WindowModel: ObservableObject {
    static let shared = WindowModel()
    @Published var page: Page = .home
    @Published var collapsed = UserDefaults.standard.bool(forKey: "sidebarCollapsed") {
        didSet { UserDefaults.standard.set(collapsed, forKey: "sidebarCollapsed") }
    }

    /// Settings opens as a sheet over the window, like a pro Mac app.
    @Published var showSettings = false
    @Published var settingsSection: SettingsSection = .general

    /// In full screen the title bar is hidden, so its space goes to the page
    /// and the sidebar button moves next to the logo.
    @Published var fullScreen = false

    func toggleSidebar() { collapsed.toggle() }
}

@MainActor
final class MainWindowController: NSObject, NSWindowDelegate, NSToolbarDelegate {
    static let shared = MainWindowController()
    private var window: NSWindow?
    private var observers = Set<AnyCancellable>()
    private static let sidebarItem = NSToolbarItem.Identifier("sotto.sidebar")

    func show() {
        if Welcome.shared.isOpen { return Welcome.shared.bringForward() }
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
            w.setContentSize(NSSize(width: 1200, height: 800))
            w.center()
            w.setFrameAutosaveName("SottoHub")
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
                .sink { [weak w] _, page in
                    w?.title = page.title
                    w?.titleVisibility = .hidden
                }
                .store(in: &observers)
            window = w
        }
        NSApp.setActivationPolicy(.regular) // Dock icon while the window is open
        window?.makeKeyAndOrderFront(nil)
        NSApp.activate(ignoringOtherApps: true)
    }

    var isOpen: Bool { window?.isVisible ?? false }

    func windowWillClose(_ notification: Notification) {
        NSApp.setActivationPolicy(.accessory)
    }

    // macOS paints the toolbar as a white strip in full screen. Hide it along
    // with the menu bar; both slide in when the pointer reaches the top.
    func window(_ window: NSWindow, willUseFullScreenPresentationOptions proposed: NSApplication.PresentationOptions = [])
        -> NSApplication.PresentationOptions {
        [.fullScreen, .autoHideToolbar, .autoHideMenuBar, .autoHideDock]
    }

    func windowWillEnterFullScreen(_ notification: Notification) { WindowModel.shared.fullScreen = true }
    func windowWillExitFullScreen(_ notification: Notification) { WindowModel.shared.fullScreen = false }
    func windowDidFailToEnterFullScreen(_ window: NSWindow) { WindowModel.shared.fullScreen = false }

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
        // macOS 26 and later put a round glass bubble behind bordered items; we want the plain icon.
        if #available(macOS 26, *) { item.isBordered = false } else { item.isBordered = true }
        item.isNavigational = true // sits before the title
        item.target = self
        item.action = #selector(toggleSidebar)
        return item
    }
}

// MARK: - Shell

enum Page: String, CaseIterable, Identifiable {
    case home, insights, dictionary, snippets, style, speech, setup, settings
    var id: String { rawValue }

    var title: String {
        switch self {
        case .home: return "Home"
        case .insights: return "Insights"
        case .dictionary: return "Dictionary"
        case .snippets: return "Snippets"
        case .style: return "Style"
        case .speech: return "Speech"
        case .setup: return "Setup"
        case .settings: return "Settings"
        }
    }

    var icon: String { self == .speech ? "microphone" : rawValue }
}

struct MainView: View {
    @EnvironmentObject var app: AppState
    @ObservedObject private var model = WindowModel.shared
    /// The page panel is wide enough for bigger tiles, text and spacing.
    @State private var roomy = false

    var body: some View {
        HStack(spacing: 0) {
            Sidebar(page: $model.page, compact: model.collapsed)
                .frame(width: model.collapsed ? 68 : 232)

            // Pages sit on an inset panel, a step lighter than the window.
            ScrollView {
                Group {
                    switch model.page {
                    case .home: HomePage(page: $model.page)
                    case .insights: InsightsPage()
                    case .dictionary: DictionaryPage()
                    case .snippets: SnippetsPage()
                    case .style: StylePage()
                    case .setup: SetupPage()
                    case .speech, .settings: SetupPage() // these live in the Settings sheet
                    }
                }
                .environment(\.roomy, roomy)
                .padding(.horizontal, 44)
                .padding(.top, roomy ? 56 : 36)
                .padding(.bottom, roomy ? 64 : 44)
                // One column for every page, so they all share the same edges.
                .frame(maxWidth: roomy ? 1180 : 1080, alignment: .topLeading)
                .frame(maxWidth: .infinity, alignment: .top)
                .subtleScrollbars()
            }
            .scrollIndicators(.automatic)
            .onGeometryChange(for: Bool.self) { $0.size.width >= 1160 } action: { roomy = $0 }
            .background(RoundedRectangle(cornerRadius: Radius.container, style: .circular).fill(Color.sheet))
            .clipShape(RoundedRectangle(cornerRadius: Radius.container, style: .circular))
            .padding(.top, model.fullScreen ? 10 : 52)
            .padding(.trailing, 10)
            .padding(.bottom, 10)
        }
        .animation(.spring(duration: 0.3, bounce: 0.05), value: model.collapsed)
        .foregroundStyle(Color.text)
        .tint(Color.accent)
        .background(Color.wash)
        .background(VisualEffect().ignoresSafeArea())
        .background {
            Button("Toggle sidebar") { model.toggleSidebar() }
                .keyboardShortcut("s", modifiers: [.control, .command])
                .opacity(0)
                .allowsHitTesting(false)
            Button("Settings") { model.showSettings = true }
                .keyboardShortcut(",", modifiers: .command)
                .opacity(0)
                .allowsHitTesting(false)
        }
        .ignoresSafeArea()
        .sheet(isPresented: $model.showSettings) {
            SettingsSheet().environmentObject(app)
        }
        .onAppear {
            #if DEBUG
            // `open Sotto.app --args -page style` opens straight to a page.
            if let p = Page(rawValue: UserDefaults.standard.string(forKey: "page") ?? "") {
                if p == .settings || p == .speech {
                    model.settingsSection = p == .speech ? .speech : .general
                    model.showSettings = true
                } else { model.page = p }
                return
            }
            #endif
            if !app.isReady { model.page = .setup }
        }
    }
}

private struct Sidebar: View {
    @EnvironmentObject var app: AppState
    @ObservedObject private var model = WindowModel.shared
    @Binding var page: Page
    let compact: Bool

    var body: some View {
        VStack(alignment: compact ? .center : .leading, spacing: 4) {
            HStack(spacing: 9) {
                SottoMarkShape()
                    .fill(Color.accent)
                    .frame(width: 24, height: 22)
                if !compact {
                    Text("Sotto").font(.app(22, .semibold))
                    Spacer(minLength: 0)
                    if model.fullScreen { sidebarButton }
                }
            }
            .frame(minHeight: 30)
            .padding(.leading, compact ? 0 : 12)
            .padding(.bottom, compact && model.fullScreen ? 6 : 22)
            if compact && model.fullScreen { sidebarButton.padding(.bottom, 12) }

            ForEach([Page.home, .insights, .dictionary, .snippets, .style]) { p in
                SidebarItem(title: p.title, icon: p.icon, selected: page == p,
                            compact: compact) { page = p }
            }
            Spacer()
            if !app.isReady && !compact {
                StatusBlock(page: $page).padding(.bottom, 10)
            }
            Rectangle().fill(Color.line).frame(height: 1).padding(.horizontal, 8).padding(.bottom, 8)
            SidebarItem(title: "Settings", icon: "settings", selected: false, compact: compact) {
                model.settingsSection = .general
                model.showSettings = true
            }
            SidebarItem(title: "Help", icon: "help", selected: false, compact: compact) {
                if let url = URL(string: "https://github.com/FikrSam/sotto#readme") { NSWorkspace.shared.open(url) }
            }
        }
        .padding(.horizontal, compact ? 10 : 14)
        .padding(.top, model.fullScreen ? 28 : 60)
        .padding(.bottom, 16)
    }

    private var sidebarButton: some View {
        IconButton("sidebar", "Show or hide the sidebar (⌃⌘S)", size: 17) { model.toggleSidebar() }
    }
}

private struct RoomyKey: EnvironmentKey { static let defaultValue = false }

extension EnvironmentValues {
    /// True on big windows and in full screen.
    var roomy: Bool {
        get { self[RoomyKey.self] }
        set { self[RoomyKey.self] = newValue }
    }
}

private struct SidebarItem: View {
    let title: String
    let icon: String
    let selected: Bool
    let compact: Bool
    let action: () -> Void
    @State private var hover = false

    var body: some View {
        Button(action: action) {
            HStack(spacing: 12) {
                Icon(icon, size: 18, filled: selected)
                    .foregroundStyle(selected ? Color.accent : Color.soft)
                .frame(width: 20)
                if !compact {
                    Text(title).font(.app(14))
                    Spacer(minLength: 0)
                }
            }
            .foregroundStyle(selected ? Color.text : Color.soft)
            .padding(.horizontal, compact ? 0 : 12)
            .frame(width: compact ? 44 : nil, height: 40)
            .frame(maxWidth: compact ? nil : .infinity, alignment: .leading)
            .background(RoundedRectangle(cornerRadius: Radius.inner, style: .circular)
                .fill(Color.soft.opacity(selected ? 0.18 : (hover ? 0.10 : 0))))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .help(compact ? title : "")
        .accessibilityAddTraits(selected ? .isSelected : [])
        .accessibilityLabel(title)
        .onHover { hover = $0 }
    }
}

/// Shown at the bottom of the sidebar until setup is done.
private struct StatusBlock: View {
    @EnvironmentObject var app: AppState
    @Binding var page: Page

    var body: some View {
        Button { page = .setup } label: {
            VStack(alignment: .leading, spacing: 10) {
                HStack {
                    Text("Finish setup").font(.app(13, .semibold))
                    Spacer()
                    Text("\(app.setupTotal - app.setupRemaining) of \(app.setupTotal)")
                        .font(.app(12, .medium))
                        .foregroundStyle(Color.soft)
                        .monospacedDigit()
                }
                HStack(spacing: 4) {
                    ForEach(0..<app.setupTotal, id: \.self) { i in
                        Capsule()
                            .fill(i < app.setupTotal - app.setupRemaining ? Color.accent : Color.primary.opacity(0.12))
                            .frame(height: 4)
                    }
                }
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 12)
            .lifted(Radius.inner + 2, fill: .card)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .animation(.spring(duration: 0.3), value: app.setupRemaining)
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

// MARK: - Type

/// The app's typefaces, bundled in Resources/Fonts: Plus Jakarta Sans for
/// everything you read, Geist Mono for keys and times. Scripts they don't
/// cover fall back to the system font, as does everything if they're missing.
///
/// Sizes: 12 captions, 13 controls and details, 14 body, 16 card titles,
/// 22 wordmark, 28 page titles and stats, 54 the Insights total. Keep to these.
enum AppFont {
    static let family = "Plus Jakarta Sans"
    static let mono = "Geist Mono"

    static let available: Bool = {
        let folder = Bundle.main.resourceURL?.appendingPathComponent("Fonts")
        let files = (try? FileManager.default.contentsOfDirectory(at: folder ?? URL(fileURLWithPath: "/nonexistent"),
                                                                  includingPropertiesForKeys: nil)) ?? []
        for url in files where ["ttf", "otf"].contains(url.pathExtension.lowercased()) {
            CTFontManagerRegisterFontsForURL(url as CFURL, .process, nil)
        }
        return Set([family, mono]).isSubset(of: NSFontManager.shared.availableFontFamilies)
    }()
}

extension Font {
    static func app(_ size: CGFloat, _ weight: Font.Weight = .regular) -> Font {
        AppFont.available ? .custom(AppFont.family, size: size).weight(weight) : .system(size: size, weight: weight)
    }

    static func mono(_ size: CGFloat, _ weight: Font.Weight = .regular) -> Font {
        AppFont.available ? .custom(AppFont.mono, size: size).weight(weight)
            : .system(size: size, weight: weight, design: .monospaced)
    }
}

// MARK: - Building blocks

struct PageHeader<Trailing: View>: View {
    let title: String
    @ViewBuilder var trailing: Trailing
    @Environment(\.roomy) private var roomy

    init(_ title: String, @ViewBuilder trailing: () -> Trailing) {
        self.title = title
        self.trailing = trailing()
    }

    var body: some View {
        HStack(spacing: 8) {
            Text(title).font(.app(roomy ? 34 : 28, .semibold))
            Spacer()
            trailing
        }
        .frame(minHeight: 34)
        .padding(.bottom, roomy ? 28 : 18)
    }
}

extension PageHeader where Trailing == EmptyView {
    init(_ title: String) { self.init(title) { EmptyView() } }
}

/// A part of a page: a heading, its content, and space around it. The section
/// itself is never boxed; a list inside it goes in a `ListBox`.
struct PageSection<Content: View>: View {
    let title: String
    var info: String? = nil
    @ViewBuilder var content: Content
    @Environment(\.roomy) private var roomy

    init(_ title: String, info: String? = nil, @ViewBuilder content: () -> Content) {
        self.title = title
        self.info = info
        self.content = content()
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            InfoLabel(title, info: info)
                .font(.app(roomy ? 18 : 16, .semibold))
                .accessibilityAddTraits(.isHeader)
            content
        }
        .frame(maxWidth: .infinity, alignment: .topLeading)
    }
}

/// A name with its control. The note shows up when you point at the row.
struct ControlRow<Trailing: View>: View {
    let title: String
    var info: String? = nil
    @ViewBuilder var trailing: Trailing
    @State private var hover = false

    var body: some View {
        HStack {
            InfoLabel(title, info: info, revealed: hover)
            Spacer()
            trailing
        }
        .font(.app(14))
        .frame(minHeight: 56)
        .contentShape(Rectangle())
        .onHover { hover = $0 }
    }
}

/// Holds a list or a set of rows together: a soft fill, no outline, room inside.
/// Headings, tiles and big numbers sit straight on the page instead.
struct ListBox<Content: View>: View {
    @ViewBuilder var content: Content
    @Environment(\.roomy) private var roomy
    var body: some View {
        LazyVStack(spacing: 0) { content }
            .padding(.horizontal, roomy ? 30 : 24)
            .padding(.vertical, roomy ? 14 : 10)
            .lifted()
    }
}

/// The soft highlight behind a list row you point at.
struct RowHighlight: View {
    let on: Bool
    var body: some View {
        RoundedRectangle(cornerRadius: Radius.inner, style: .circular)
            .fill(Color.soft.opacity(on ? 0.10 : 0))
            .padding(.horizontal, -14)
    }
}

/// A small ⓘ that shows a note on hover.
struct InfoTip: View {
    let text: String
    @State private var shown = false
    @State private var pending: Task<Void, Never>?

    init(_ text: String) { self.text = text }

    var body: some View {
        Icon("info", size: 13)
            .opacity(0.6) // follows its surroundings: it also sits on inverted tiles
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
                    .font(.app(13))
                    // Its own colour: never the colour of what it's attached to
                    // (a selected card's dark text stayed dark on the popover).
                    .foregroundStyle(Color(nsColor: .labelColor))
                    .frame(width: 240, alignment: .leading)
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(12)
            }
            .accessibilityLabel(text)
    }
}

/// A label with a note. The ⓘ stays out of sight until you point at the label
/// (or at the row it's in); VoiceOver always reads the note.
struct InfoLabel: View {
    let title: String
    let info: String?
    var revealed = false
    @State private var hover = false

    init(_ title: String, info: String?, revealed: Bool = false) {
        self.title = title
        self.info = info
        self.revealed = revealed
    }
    var body: some View {
        HStack(spacing: 6) {
            Text(title)
            if let info { InfoTip(info).opacity(hover || revealed ? 1 : 0).accessibilityHidden(true) }
        }
        .contentShape(Rectangle())
        .onHover { hover = $0 }
        .animation(.easeOut(duration: 0.12), value: hover || revealed)
        .accessibilityElement(children: .combine)
        .accessibilityHint(info ?? "")
    }
}

struct Keycap: View {
    let label: String
    var size: CGFloat = 13
    var body: some View {
        label.reduce(Text("")) { text, c in
            // The mono font has no modifier symbols; the system font's are the right size.
            text + Text(String(c)).font("⌃⌥⇧⌘".contains(c) ? .system(size: size, weight: .medium) : .mono(size, .medium))
        }
            .padding(.horizontal, size * 0.55)
            .padding(.vertical, size * 0.25)
            .lifted(size * 0.35, fill: .tile, shadow: .clear)
    }
}

/// Wraps children onto new lines, for word chips.
struct FlowLayout: Layout {
    var spacing: CGFloat = 8
    var centered = false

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
        let sizes = subviews.map { $0.sizeThatFits(.unspecified) }
        var y = bounds.minY, first = 0
        while first < subviews.count {
            var end = first, width: CGFloat = 0, height: CGFloat = 0
            while end < subviews.count, end == first || width + spacing + sizes[end].width <= bounds.width {
                width += sizes[end].width + (end == first ? 0 : spacing)
                height = max(height, sizes[end].height)
                end += 1
            }
            var x = bounds.minX + (centered ? (bounds.width - width) / 2 : 0)
            for i in first..<end {
                subviews[i].place(at: CGPoint(x: x, y: y), proposal: ProposedViewSize(sizes[i]))
                x += sizes[i].width + spacing
            }
            y += height + spacing
            first = end
        }
    }
}

// MARK: - Scrollbars

/// Thin overlay scrollbars that show only while scrolling, whatever the
/// system's "Show scroll bars" setting. Put `.subtleScrollbars()` on a ScrollView.
private struct ScrollerStyler: NSViewRepresentable {
    final class Probe: NSView {
        private var observer: NSObjectProtocol?

        override func viewDidMoveToWindow() {
            super.viewDidMoveToWindow()
            apply()
            // macOS resets the style when the system preference or mouse changes.
            observer = NotificationCenter.default.addObserver(
                forName: NSScroller.preferredScrollerStyleDidChangeNotification, object: nil, queue: .main
            ) { [weak self] _ in self?.apply() }
        }

        func apply() {
            DispatchQueue.main.async { [weak self] in
                guard let scroll = self?.enclosingScrollView else { return }
                scroll.scrollerStyle = .overlay
                scroll.autohidesScrollers = true
                scroll.hasHorizontalScroller = false
                scroll.scrollerKnobStyle = .default
                scroll.drawsBackground = false
            }
        }

        deinit { if let observer { NotificationCenter.default.removeObserver(observer) } }
    }

    func makeNSView(context: Context) -> Probe { Probe() }
    func updateNSView(_ view: Probe, context: Context) { view.apply() }
}

extension View {
    /// Content inside a ScrollView: makes that ScrollView's scrollbars thin and auto-hiding.
    func subtleScrollbars() -> some View {
        background(ScrollerStyler().frame(width: 0, height: 0))
    }
}
