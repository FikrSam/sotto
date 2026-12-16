import AppKit

/// A modifier key, by side (Right ⌥ is not Left ⌥).
enum ModKey: String, Codable, CaseIterable {
    case fn, leftControl, rightControl, leftOption, rightOption, leftShift, rightShift, leftCommand, rightCommand

    /// Device-specific bit in the event flags.
    var bit: UInt64 {
        switch self {
        case .leftControl: return 0x0001
        case .leftShift: return 0x0002
        case .rightShift: return 0x0004
        case .leftCommand: return 0x0008
        case .rightCommand: return 0x0010
        case .leftOption: return 0x0020
        case .rightOption: return 0x0040
        case .rightControl: return 0x2000
        case .fn: return 0x80_0000
        }
    }

    var symbol: String {
        switch self {
        case .fn: return "fn"
        case .leftControl, .rightControl: return "⌃"
        case .leftOption, .rightOption: return "⌥"
        case .leftShift, .rightShift: return "⇧"
        case .leftCommand, .rightCommand: return "⌘"
        }
    }

    /// Shown when the shortcut is this key alone.
    var sidedName: String {
        switch self {
        case .fn: return "fn"
        case .leftControl, .leftOption, .leftShift, .leftCommand: return "Left \(symbol)"
        case .rightControl, .rightOption, .rightShift, .rightCommand: return "Right \(symbol)"
        }
    }

    static let allBits = allCases.reduce(UInt64(0)) { $0 | $1.bit }

    /// The modifiers held in these flags, in Mac order (fn ⌃ ⌥ ⇧ ⌘).
    static func held(in flags: UInt64) -> [ModKey] {
        allCases.filter { flags & $0.bit != 0 }
    }
}

/// The talk key: one or more modifiers, optionally with one other key.
struct Shortcut: Codable, Equatable {
    var mods: [ModKey]
    var key: UInt16? = nil
    var keyName: String? = nil

    static let fn = Shortcut(mods: [.fn])

    var bits: UInt64 { mods.reduce(0) { $0 | $1.bit } }
    var isFnOnly: Bool { mods == [.fn] && key == nil }

    /// Keycap labels, e.g. ["Right ⌥"], ["⌃", "⌥"], ["⌥", "Space"].
    var parts: [String] {
        if key == nil, mods.count == 1 { return [mods[0].sidedName] }
        return mods.map(\.symbol) + (keyName.map { [$0] } ?? [])
    }

    var display: String { parts.joined(separator: " ") }

    // MARK: Saving

    private static let storeKey = "shortcut"

    static var current: Shortcut {
        let d = UserDefaults.standard
        if let data = d.data(forKey: storeKey), let s = try? JSONDecoder().decode(Shortcut.self, from: data) { return s }
        // Before custom shortcuts there were four choices (Prefs "talkKey").
        switch d.string(forKey: "talkKey") {
        case "rightOption": return Shortcut(mods: [.rightOption])
        case "rightCommand": return Shortcut(mods: [.rightCommand])
        case "rightControl": return Shortcut(mods: [.rightControl])
        default: return .fn
        }
    }

    func save() {
        if let data = try? JSONEncoder().encode(self) { UserDefaults.standard.set(data, forKey: Self.storeKey) }
    }

    // MARK: Recording

    /// A readable name for a non-modifier key.
    static func name(for keyCode: UInt16, characters: String?) -> String {
        let special: [UInt16: String] = [
            49: "Space", 36: "Return", 48: "Tab", 51: "Delete", 117: "⌦", 53: "Esc",
            123: "←", 124: "→", 125: "↓", 126: "↑", 115: "Home", 119: "End", 116: "Page Up", 121: "Page Down",
            122: "F1", 120: "F2", 99: "F3", 118: "F4", 96: "F5", 97: "F6", 98: "F7", 100: "F8",
            101: "F9", 109: "F10", 103: "F11", 111: "F12", 105: "F13", 107: "F14", 113: "F15",
            106: "F16", 64: "F17", 79: "F18", 80: "F19", 90: "F20",
        ]
        if let name = special[keyCode] { return name }
        return (characters ?? "?").uppercased()
    }

    /// Function and navigation keys are fine alone; letters, digits and the
    /// like need a modifier, or they'd stop working for typing.
    static func usableAlone(_ keyCode: UInt16) -> Bool {
        let alone: Set<UInt16> = [122, 120, 99, 118, 96, 97, 98, 100, 101, 109, 103, 111,
                                  105, 107, 113, 106, 64, 79, 80, 90]
        return alone.contains(keyCode)
    }
}
