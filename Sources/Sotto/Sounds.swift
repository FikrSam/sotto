import AppKit

/// Sotto's own sounds (Resources/Sounds, made by scripts/make-sounds.py).
enum Sounds: String {
    case start, stop, step, success, wake

    /// Plays unless Sounds is off in Settings.
    @MainActor static func play(_ sound: Sounds) {
        guard Prefs.bool(Prefs.sounds), let player = load(sound) else { return }
        player.volume = sound == .wake ? 0.5 : 0.3
        player.play()
        if sound == .wake { playing = player }
    }

    /// Fades out the welcome music, if it's still going.
    @MainActor static func hush() {
        guard let player = playing else { return }
        playing = nil
        Task { @MainActor in
            while player.volume > 0.02, player.isPlaying {
                player.volume *= 0.75
                try? await Task.sleep(for: .milliseconds(30))
            }
            player.stop()
        }
    }

    @MainActor private static var playing: NSSound?

    /// A fresh copy each time, so quick repeats overlap instead of cutting off.
    @MainActor private static func load(_ sound: Sounds) -> NSSound? {
        if cache[sound] == nil, let url = ["wav", "m4a"].lazy
            .compactMap({ Bundle.main.url(forResource: sound.rawValue, withExtension: $0, subdirectory: "Sounds") }).first {
            cache[sound] = NSSound(contentsOf: url, byReference: false)
        }
        return cache[sound]?.copy() as? NSSound
    }

    @MainActor private static var cache: [Sounds: NSSound] = [:]
}
