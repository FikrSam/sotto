# Sotto

Hold a key, speak, let go. Clean text lands at your cursor, in any Mac app.

A native macOS menu bar remake of the idea behind [voxa](https://github.com/FikrSam/voxa) (Windows).
Speech-to-text runs on Groq's Whisper (`whisper-large-v3-turbo`); optional clean-up uses `openai/gpt-oss-20b` on Groq.

## Build

```bash
scripts/build.sh release --run
```

Produces `build/Sotto.app` (needs Xcode / Swift 6, macOS 14+). The script signs with your
Apple Development identity if you have one, so macOS remembers permissions between builds.

## First run

1. Paste a free Groq key ([console.groq.com/keys](https://console.groq.com/keys)).
2. Allow Microphone and Accessibility.
3. Using fn as the talk key? In System Settings → Keyboard, set “Press 🌐 key to” to “Do Nothing”.

Then hold **fn**, talk, release. Double-tap fn for hands-free, `esc` cancels.

## Layout

| File | What it does |
|---|---|
| `AppState.swift` | The flow: key → record → Groq → paste, plus history and settings |
| `HotkeyMonitor.swift` | Watches the talk key system-wide |
| `AudioRecorder.swift` | 16 kHz mono WAV with a level meter |
| `Groq.swift` | Whisper + clean-up calls, clean-up prompt |
| `Paster.swift` | Pastes at the cursor, restores your clipboard |
| `Pill.swift` | The floating waveform pill |
| `MainWindow.swift` | Home, Style, Words, Settings |
| `scripts/make-icon.swift` | Draws the app icon |

Data lives in `~/Library/Application Support/Sotto`; the API key lives in the Keychain.
