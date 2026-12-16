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

    /// Icon name (Home shows the logo instead).
    var icon: String {
        switch self {
        case .home: return "sparkles"
        case .insights: return "insights"
        case .dictionary: return "book"
        case .snippets: return "snippet"
        case .style: return "pen"
        case .speech: return "microphone"
        case .setup: return "checklist"
        case .settings: return "settings"
        }
    }
}

struct MainView: View {
    @EnvironmentObject var app: AppState
    @ObservedObject private var model = WindowModel.shared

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
                .padding(.horizontal, 44)
                .padding(.top, 36)
                .padding(.bottom, 44)
                .frame(maxWidth: 1080, alignment: .topLeading)
                .frame(maxWidth: .infinity, alignment: .top)
                .subtleScrollbars()
            }
            .scrollIndicators(.automatic)
            .background(RoundedRectangle(cornerRadius: Radius.container, style: .circular).fill(Color.sheet))
            .clipShape(RoundedRectangle(cornerRadius: Radius.container, style: .circular))
            .padding(.top, 52)
            .padding(.trailing, 10)
            .padding(.bottom, 10)
        }
        .animation(.spring(duration: 0.3, bounce: 0.05), value: model.collapsed)
        .tint(Color.control) // monochrome controls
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
                    .fill(Color.brand)
                    .frame(width: 24, height: 22)
                if !compact {
                    Text("Sotto").font(.app(22, .semibold))
                }
            }
            .padding(.leading, compact ? 0 : 12)
            .padding(.bottom, 26)

            ForEach([Page.home, .insights, .dictionary, .snippets, .style]) { p in
                SidebarItem(title: p.title, icon: p.icon, isLogo: p == .home, selected: page == p,
                            compact: compact) { page = p }
            }
            Spacer()
            if !app.isReady && !compact {
                StatusBlock(page: $page).padding(.bottom, 10)
            }
            Rectangle().fill(Color.line).frame(height: 1).padding(.horizontal, 8).padding(.bottom, 8)
            SidebarItem(title: "Settings", icon: "settings", isLogo: false, selected: false, compact: compact) {
                model.settingsSection = .general
                model.showSettings = true
            }
            SidebarItem(title: "Help", icon: "help", isLogo: false, selected: false, compact: compact) {
                if let url = URL(string: "https://github.com/FikrSam/sotto#readme") { NSWorkspace.shared.open(url) }
            }
        }
        .padding(.horizontal, compact ? 10 : 14)
        .padding(.top, 64)
        .padding(.bottom, 16)
    }
}

private struct SidebarItem: View {
    let title: String
    let icon: String
    let isLogo: Bool
    let selected: Bool
    let compact: Bool
    let action: () -> Void
    @State private var hover = false

    var body: some View {
        Button(action: action) {
            HStack(spacing: 12) {
                Group {
                    if isLogo {
                        SottoMarkShape().fill(.foreground).frame(width: 17, height: 15)
                    } else {
                        Icon(icon, size: 18)
                    }
                }
                .frame(width: 20)
                if !compact {
                    Text(title).font(.app(14.5))
                    Spacer(minLength: 0)
                }
            }
            .foregroundStyle(selected ? .primary : .secondary)
            .padding(.horizontal, compact ? 0 : 12)
            .frame(width: compact ? 44 : nil, height: 40)
            .frame(maxWidth: compact ? nil : .infinity, alignment: .leading)
            .background(RoundedRectangle(cornerRadius: Radius.inner, style: .circular)
                .fill(Color.primary.opacity(selected ? 0.09 : (hover ? 0.05 : 0))))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .help(compact ? title : "")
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
                        .font(.app(11.5, .medium))
                        .foregroundStyle(.secondary)
                        .monospacedDigit()
                }
                HStack(spacing: 4) {
                    ForEach(0..<app.setupTotal, id: \.self) { i in
                        Capsule()
                            .fill(i < app.setupTotal - app.setupRemaining ? Color.brand : Color.primary.opacity(0.12))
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

// MARK: - Palette

extension Color {
    private static func adaptive(dark: NSColor, light: NSColor) -> Color {
        Color(nsColor: NSColor(name: nil) { appearance in
            appearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua ? dark : light
        })
    }

    // Cool monochrome: cool whites and slate greys, no hue. Brand colours come later.

    /// White in dark mode, ink in light mode: the logo's two colours.
    static let brand = adaptive(dark: NSColor(red: 0.945, green: 0.953, blue: 0.965, alpha: 1),
                                light: NSColor(red: 0.067, green: 0.075, blue: 0.090, alpha: 1))
    /// Text on top of `brand`.
    static let onBrand = adaptive(dark: NSColor(red: 0.067, green: 0.075, blue: 0.090, alpha: 1),
                                  light: NSColor(red: 0.973, green: 0.978, blue: 0.985, alpha: 1))
    /// Cool tint over the frosted window.
    static let wash = adaptive(dark: NSColor(red: 0.075, green: 0.082, blue: 0.095, alpha: 0.66),
                               light: NSColor(red: 0.925, green: 0.937, blue: 0.953, alpha: 0.74))
    /// The inset panel pages sit on.
    static let sheet = adaptive(dark: NSColor(red: 0.110, green: 0.118, blue: 0.130, alpha: 1),
                                light: NSColor(red: 0.973, green: 0.977, blue: 0.983, alpha: 1))
    /// Panel.
    static let card = adaptive(dark: NSColor(red: 0.137, green: 0.145, blue: 0.161, alpha: 0.96),
                               light: NSColor(red: 0.992, green: 0.994, blue: 0.997, alpha: 0.97))
    /// A raised tile sitting on a card: a step lighter.
    static let tile = adaptive(dark: NSColor(red: 0.184, green: 0.192, blue: 0.208, alpha: 1),
                               light: NSColor(white: 1, alpha: 1))
    /// A step up from `card`, for fields and chips that sit on a card.
    static let raised = adaptive(dark: NSColor(white: 1, alpha: 0.07),
                                 light: NSColor(red: 0.067, green: 0.075, blue: 0.090, alpha: 0.05))
    static let line = adaptive(dark: NSColor(white: 1, alpha: 0.07),
                               light: NSColor(red: 0.067, green: 0.075, blue: 0.090, alpha: 0.08))
    /// Switches, pickers and selections: grey instead of the system's blue.
    static let control = adaptive(dark: NSColor(white: 0.6, alpha: 1),
                                  light: NSColor(red: 0.18, green: 0.196, blue: 0.22, alpha: 1))
}

// MARK: - Type

/// The app's typeface: Open Sans when it's bundled in Resources/Fonts,
/// otherwise the system font.
enum AppFont {
    static let family = "Open Sans"

    static let available: Bool = {
        let folder = Bundle.main.resourceURL?.appendingPathComponent("Fonts")
        let files = (try? FileManager.default.contentsOfDirectory(at: folder ?? URL(fileURLWithPath: "/nonexistent"),
                                                                  includingPropertiesForKeys: nil)) ?? []
        for url in files where ["ttf", "otf"].contains(url.pathExtension.lowercased()) {
            CTFontManagerRegisterFontsForURL(url as CFURL, .process, nil)
        }
        return NSFontManager.shared.availableFontFamilies.contains(family)
    }()
}

extension Font {
    static func app(_ size: CGFloat, _ weight: Font.Weight = .regular) -> Font {
        AppFont.available ? .custom(AppFont.family, size: size).weight(weight) : .system(size: size, weight: weight)
    }
}

// MARK: - Building blocks

struct PageHeader<Trailing: View>: View {
    let title: String
    let subtitle: String?
    let trailing: Trailing

    init(_ title: String, subtitle: String? = nil, @ViewBuilder trailing: () -> Trailing) {
        self.title = title
        self.subtitle = subtitle
        self.trailing = trailing()
    }

    var body: some View {
        HStack(alignment: .center, spacing: 12) {
            VStack(alignment: .leading, spacing: 4) {
                Text(title).font(.app(28, .semibold))
                if let subtitle {
                    Text(subtitle).font(.app(14)).foregroundStyle(.secondary)
                }
            }
            Spacer()
            trailing
        }
        .padding(.bottom, 24)
    }
}

/// Small uppercase heading over a list, e.g. TODAY.
struct SectionLabel: View {
    let text: String
    init(_ text: String) { self.text = text }
    var body: some View {
        Text(text.uppercased())
            .font(.app(12, .semibold))
            .tracking(1)
            .foregroundStyle(.secondary)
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
            .lifted()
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
                .font(.app(13, .medium))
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
        .font(.app(14))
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
        Icon("info", size: 13)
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
            .font(.app(size, .semibold))
            .padding(.horizontal, size * 0.65)
            .padding(.vertical, size * 0.25)
            .lifted(size * 0.35, fill: .tile, depth: 0.25)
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
