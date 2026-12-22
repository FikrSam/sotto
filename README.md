# Sotto

Hold a key, speak, let go. Clean text lands at your cursor, in any Mac app.

A free, open-source alternative to Wispr Flow, built as a native macOS menu bar app.
Free by default: speech and clean-up run on your Mac with Apple's on-device models.

<a href="https://sotto-mac.vercel.app"><img src="assets/demo.webp" width="100%" alt="Someone says “Hi Noor, um, I loved the, uh, first draft. Could we, um, make the ending shorter?” and Sotto types it into an email without the ums."></a>

**[Download Sotto for Mac](https://github.com/FikrSam/sotto/releases/latest)** · [See more on the site](https://sotto-mac.vercel.app)

## What it does

- **Dictation anywhere.** Hold your talk key (fn, any modifier, or a combination like ⌥ Space), talk, release.
  Double-tap for hands-free, `esc` cancels. Nothing at the start gets cut off: the mic keeps
  half a second of pre-roll while it's warm.
- **Polish.** Removes filler words, keeps self-corrections ("at two, actually three" → "at three"),
  fixes punctuation, and applies a style: Clean, Message, Email, AI prompt or Notes.
- **Per-app styles.** Email in Mail, Message in Slack, AI prompt in Cursor, and so on. Editable.
- **Voice commands.** "Sotto, make this more formal" rewrites the selected text; with nothing
  selected, "Sotto, write a thank-you note" writes new text.
- **Words.** Names and terms Sotto should always spell your way.
- **Languages.** Pick the ones you speak, and Sotto stops guessing at others.
- **Quiet when you are.** Silence, key clicks and room noise are never typed or sent anywhere.
- **Today.** Words over the last 30 days, speaking speed, time saved, streak, last thing you said.

## Speech engines

| | Engine | Notes |
|---|---|---|
| Free | **Apple** (default) | Apple's on-device model, macOS 26+. Private, offline, no account. One-time model download. |
| Free | Parakeet | NVIDIA Parakeet TDT v3 on your Mac, via FluidAudio. Fastest; English + 24 European languages. ~490 MB download, Apple silicon. |
| Free | Whisper | OpenAI Whisper on your Mac, via WhisperKit. ~100 languages. Small (217 MB) or Large v3 Turbo (627 MB). |
| Free | Groq | Whisper Large v3 Turbo. Free tier with daily limits. |
| Free | Gemini | Google AI Studio free tier. |
| Paid | OpenAI | `gpt-4o-mini-transcribe`. |
| Paid | Deepgram | Nova-3. |

If a cloud engine fails (offline, out of quota, bad key), Sotto falls back to the on-device model.
Polish and commands run on Groq when that's the engine, otherwise on Apple Intelligence.
Keys live in the Keychain.

## Install (from the DMG)

1. Open `Sotto-<version>.dmg` and drag **Sotto** into **Applications**.
2. Open Sotto. Because it isn't notarized, macOS says it can't check it for
   malicious software. Click **Done**, then open **System Settings → Privacy & Security**,
   scroll down and click **Open Anyway** next to Sotto, and confirm. This is needed once.
3. Allow Microphone and Accessibility when Sotto asks, and follow its Setup page.

After installing a new version, macOS may ask for Accessibility again: the app isn't signed
with a Developer ID, so macOS treats each version as a new app.

## Release

```bash
scripts/make-dmg.sh
```

Writes `dist/Sotto-<version>.dmg`: a universal app (Apple silicon + Intel), ad-hoc signed so it
carries no personal certificate. Bump `CFBundleShortVersionString` in `Resources/Info.plist`
before each release.

## Build

```bash
scripts/build.sh release --run
```

Produces `build/Sotto.app` (Xcode / Swift 6, macOS 14+; on-device features need macOS 26).
The script signs with your Apple Development identity if you have one, so macOS remembers
the Microphone and Accessibility grants between builds.

```bash
swift test
```

Debug builds (`scripts/build.sh debug`) add preview and test launch flags; see
`Sources/Sotto/DevHooks.swift`. Release builds don't include them.

## First run

1. Allow Microphone and Accessibility.
2. Download the on-device speech model (Setup or Speech page), or pick a cloud engine and add a key.
3. Using fn? In System Settings → Keyboard, set “Press 🌐 key to” to “Do Nothing”.

## Layout

| File | What it does |
|---|---|
| `AppState.swift` | The flow: key → record → transcribe → polish/command → paste; history and settings |
| `AudioRecorder.swift` | Live 16 kHz recording with pre-roll and a warm mic |
| `HotkeyMonitor.swift`, `Shortcut.swift` | The talk key: any key or combination, watched system-wide |
| `LocalModels.swift` | Downloads and runs Parakeet and Whisper |
| `Controls.swift` | Switches, segmented control, menus, the shortcut recorder |
| `Engines.swift` | Providers, Polish, HTTP |
| `OnDevice.swift` | Apple speech (file and live) and Apple Intelligence |
| `Commands.swift` | "Sotto, …" voice commands |
| `AppStyles.swift` | Per-app styles |
| `Paster.swift` | Pastes at the cursor, reads the selection, restores your clipboard |
| `Pill.swift` | The floating waveform pill |
| `Welcome.swift`, `WelcomeSteps.swift`, `VoiceLine.swift` | The first-run welcome and its animated line |
| `BeforeAfter.swift` | What you said beside what Sotto wrote |
| `MainWindow.swift`, `Pages.swift`, `SpeechPage.swift` | The window |
| `Palette.swift`, `Depth.swift`, `Icon.swift`, `SottoMark.swift` | Colors, surfaces, icons, the logo |
| `Sounds.swift` | Sotto's sounds, made by `scripts/make-sounds.py` |
| `Resources/Sotto.icon` | The app icon, layered for light, dark, clear and tinted modes (open in Icon Composer) |
| `scripts/` | Build, DMG and sounds |

Icons are SF Symbols, mapped from Sotto's own names in `Icon.swift`.
Data lives in `~/Library/Application Support/Sotto`.

## License

Sotto is open source under the [MIT License](LICENSE).

Speech models are downloaded inside the app, not bundled:
[Parakeet TDT v3](https://huggingface.co/nvidia/parakeet-tdt-0.6b-v3) by NVIDIA (CC-BY-4.0), run with
[FluidAudio](https://github.com/FluidInference/FluidAudio) (Apache 2.0);
[Whisper](https://github.com/openai/whisper) by OpenAI (MIT), run with
[WhisperKit](https://github.com/argmaxinc/WhisperKit) by Argmax (MIT).
