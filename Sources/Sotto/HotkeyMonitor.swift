import AppKit
import CoreGraphics
import OSLog

private let log = Logger(subsystem: "app.sotto.mac", category: "hotkey")

/// Watches the talk shortcut system-wide with a keyboard event tap (needs
/// Accessibility). Modifier-only shortcuts pass through untouched; a shortcut
/// with a normal key (⌥ Space) swallows that key, so nothing gets typed.
final class HotkeyMonitor {
    var onDown: (() -> Void)?
    var onUp: (() -> Void)?
    /// Any other key pressed anywhere. Used for Escape and for cancelling when
    /// the talk key turns out to be part of another shortcut.
    var onOtherKey: ((UInt16) -> Void)?

    private var tap: CFMachPort?
    private var source: CFRunLoopSource?
    private var shortcut = Shortcut.fn
    private(set) var isDown = false

    /// Sets the shortcut without touching the system (for tests).
    func configure(_ shortcut: Shortcut) { self.shortcut = shortcut; isDown = false }

    func start(_ shortcut: Shortcut) {
        stop()
        self.shortcut = shortcut
        let mask = (1 << CGEventType.keyDown.rawValue) | (1 << CGEventType.keyUp.rawValue)
            | (1 << CGEventType.flagsChanged.rawValue)
        guard let tap = CGEvent.tapCreate(tap: .cgSessionEventTap, place: .headInsertEventTap, options: .defaultTap,
                                          eventsOfInterest: CGEventMask(mask), callback: hotkeyTapCallback,
                                          userInfo: Unmanaged.passUnretained(self).toOpaque()) else {
            log.notice("keyboard tap unavailable (Accessibility not granted yet)")
            return // AppState starts us again once Accessibility is granted
        }
        self.tap = tap
        source = CFMachPortCreateRunLoopSource(kCFAllocatorDefault, tap, 0)
        CFRunLoopAddSource(CFRunLoopGetMain(), source, .commonModes)
        CGEvent.tapEnable(tap: tap, enable: true)
        log.notice("listening for \(shortcut.display, privacy: .public)")
    }

    func stop() {
        if let tap { CGEvent.tapEnable(tap: tap, enable: false) }
        if let source { CFRunLoopRemoveSource(CFRunLoopGetMain(), source, .commonModes) }
        tap = nil
        source = nil
        isDown = false
    }

    /// Modifier bits that matter for this shortcut. The fn bit rides along on
    /// function and arrow keys, so it only counts if the shortcut uses fn.
    private func bits(_ flags: CGEventFlags) -> UInt64 {
        var b = flags.rawValue & ModKey.allBits
        if !shortcut.mods.contains(.fn) { b &= ~ModKey.fn.bit }
        return b
    }

    func handle(_ type: CGEventType, _ event: CGEvent) -> Unmanaged<CGEvent>? {
        let pass = Unmanaged.passUnretained(event)
        switch type {
        case .tapDisabledByTimeout, .tapDisabledByUserInput:
            if let tap { CGEvent.tapEnable(tap: tap, enable: true) }
            return pass

        case .flagsChanged:
            guard shortcut.key == nil else { return pass }
            let held = bits(event.flags)
            let required = shortcut.bits
            if !isDown, held == required {
                isDown = true
                onDown?()
            } else if isDown, held != required {
                isDown = false
                // Another modifier joined in: it's a different shortcut, not dictation.
                if held & required == required { onOtherKey?(UInt16(event.getIntegerValueField(.keyboardEventKeycode))) }
                else { onUp?() }
            }
            return pass

        case .keyDown:
            let code = UInt16(event.getIntegerValueField(.keyboardEventKeycode))
            if let key = shortcut.key, code == key {
                if isDown { return nil } // swallow auto-repeat
                if bits(event.flags) == shortcut.bits {
                    isDown = true
                    onDown?()
                    return nil
                }
            }
            onOtherKey?(code)
            return pass

        case .keyUp:
            let code = UInt16(event.getIntegerValueField(.keyboardEventKeycode))
            if let key = shortcut.key, code == key, isDown {
                isDown = false
                onUp?()
                return nil
            }
            return pass

        default:
            return pass
        }
    }
}

/// C entry point for the event tap; runs on the main run loop.
private func hotkeyTapCallback(proxy: CGEventTapProxy, type: CGEventType, event: CGEvent,
                               refcon: UnsafeMutableRawPointer?) -> Unmanaged<CGEvent>? {
    guard let refcon else { return Unmanaged.passUnretained(event) }
    let monitor = Unmanaged<HotkeyMonitor>.fromOpaque(refcon).takeUnretainedValue()
    return monitor.handle(type, event)
}
