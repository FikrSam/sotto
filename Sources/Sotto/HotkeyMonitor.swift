import AppKit

/// Watches a single modifier key system-wide (needs Accessibility permission).
final class HotkeyMonitor {
    var onDown: (() -> Void)?
    var onUp: (() -> Void)?
    /// Any other key pressed anywhere. Used for Escape and for cancelling when
    /// the talk key is part of a shortcut (e.g. fn + arrow).
    var onOtherKey: ((UInt16) -> Void)?

    private var monitors: [Any] = []
    private var key: TalkKey = .fn
    private(set) var isDown = false

    func start(key: TalkKey) {
        stop()
        self.key = key
        let mask: NSEvent.EventTypeMask = [.flagsChanged, .keyDown]
        if let global = NSEvent.addGlobalMonitorForEvents(matching: mask, handler: { [weak self] in self?.handle($0) }) {
            monitors.append(global)
        }
        if let local = NSEvent.addLocalMonitorForEvents(matching: mask, handler: { [weak self] event in
            self?.handle(event)
            return event
        }) {
            monitors.append(local)
        }
    }

    func stop() {
        monitors.forEach(NSEvent.removeMonitor)
        monitors.removeAll()
        isDown = false
    }

    private func handle(_ event: NSEvent) {
        if event.type == .keyDown {
            onOtherKey?(event.keyCode)
            return
        }
        guard event.keyCode == key.keyCode else {
            // Another modifier changed while ours is held: it's a shortcut, not dictation.
            if isDown { onOtherKey?(event.keyCode) }
            return
        }
        let down = key.isDown(event.modifierFlags)
        guard down != isDown else { return }
        isDown = down
        down ? onDown?() : onUp?()
    }
}
