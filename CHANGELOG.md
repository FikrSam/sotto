# Changelog

What's new in each version of Sotto.

## 0.3.0

**A new look, a proper welcome, and voice edits that keep your meaning.**

### New
- **A welcome that gets you talking.** The first time you open Sotto, it introduces itself, sets up your languages, speech engine and permissions one step at a time, and ends with your first dictation. To see it again, open Settings and play the welcome.
- **See what Sotto changed.** Your latest dictation on Home shows what you said beside what Sotto wrote, with the words it dropped crossed out.
- **Your words, as you say them.** With Live words on, each word glides into the pill as you talk. This needs Apple's speech model.
- **Sotto's own sounds** when it starts and stops listening. You can turn them off in Settings.

### Improved
- **A new look throughout.** A clean black, white and platinum palette, a new typeface, new icons, and pages with more room to breathe, including in full screen.
- **A clearer Insights page.** Your last 30 days are drawn like the logo. Point at a day to see its number.
- **Speech engines sorted by where they run**: on your Mac, free with a key, or paid. New to Sotto? It suggests the best free one for your languages.
- **Quicker starts** for Dictionary and Snippets, with a few good first entries one click away.

### Fixed
- **Voice edits keep your meaning.** Asking Sotto to rewrite a message could change who does what: "can you tell Sam I won't make it" might become "may I inform Sam". It now keeps names, dates and who's asking.
- **Emails start with a capital letter**, and so does the line after the greeting. Chat messages can stay lowercase.

## 0.2.2

**Clean-up writes what you said, and nothing else.**

### Improved
- **Corrections work much more often.** Say "be there in ten, actually fifteen" or "in Safari, no, Firefox" and Sotto keeps only what you meant. This works best when you swap like for like: a number, a day, a name, or a phrase that starts over ("a coffee, actually a tea").
- In AI apps, a single sentence no longer turns into a one-item numbered list. Steps still do.

### Fixed
- Dictating in Mail no longer adds a "Subject:" line at the top of your message. Greetings, sign-offs and "[Your Name]" that you didn't say are removed too.
- Words from your Dictionary no longer appear in text where you didn't say them.

## 0.2.1

**Sotto stays quiet when you do.**

### New
- **Pick the languages you speak.** Choose them during setup or in Settings › General. English is ticked to start with. Whisper and the cloud engines then choose from your languages instead of guessing at every one they know. Parakeet keeps to your alphabet, and Apple's engine listens in your main language.

### Improved
- Icons are bolder and easier to see.

### Fixed
- Holding the key without talking no longer types "Sotto", "Thank you" or other made-up words. Sotto now checks that someone is speaking first. If nobody is, nothing is transcribed or sent anywhere.

### Good to know
- If you had chosen a single language before, it carries over. "Auto-detect" becomes English, plus your Mac's language if that's a different one.

## 0.2.0

**Faster, more private dictation, and a new look.**

### New
- **Two free speech models that run on your Mac.** Download Parakeet or Whisper once from Settings › Speech. After that they work offline, with no account or key.
  - **Parakeet** (by NVIDIA) is the fastest: under a tenth of a second for ten seconds of speech, and often more accurate than Apple's model. It covers English and 24 other European languages and is a 490 MB download. Needs a Mac with Apple silicon.
  - **Whisper** (by OpenAI) understands about 100 languages, including Amharic, Arabic, Hindi and Japanese. Choose Small (217 MB) or Large v3 Turbo (627 MB).
- **Any talk key you like.** Set one key (Right ⌥, fn), a combination (⌃⌥), a key with a modifier (⌥ Space), or a function key. Press the keys and Sotto records them. In combinations like ⌥ Space, Sotto swallows the key, so no stray space lands in your document.
- **Snippets.** Say a short trigger, such as "my address", and Sotto types the full text.
- **Corrections in your Dictionary.** Tell Sotto what it keeps mishearing ("so toe" → "Sotto") and it fixes it every time.
- **Clean-up levels.** None, Light or Medium: decide how much Sotto tidies what you said.
- **Formats for the app you're in.** Clean-up knows whether you're writing in Mail, Slack or a code editor.
- **Light, Dark or System appearance**, in Settings › General.
- **History you can use.** Search it, copy any dictation, undo a clean-up to get your original words back, delete entries, or export everything.

### Improved
- **A redesigned window.** A Home page with your recent dictations, stats and tips, separate pages for Insights, Dictionary, Snippets and Style, and a sidebar that collapses to icons. Settings now open in their own panel.
- **A calmer look.** Flat, cool monochrome surfaces, cleaner icons, and scrollbars that stay out of the way.
- **Modern controls.** New switches, selectors and menus throughout.
- **Quicker clean-up.** Sotto gets Apple Intelligence ready while you're still talking.

### Fixed
- Info bubbles now show readable text in dark mode.

### Good to know
- If you used Right ⌥, Right ⌘ or Right ⌃ as your talk key, it carries over.
- The app download is larger (about 57 MB) because of the new speech engines. The speech models themselves are downloaded only if you choose them.

## 0.1.1

- A layered app icon that looks right in every macOS icon style: light, dark, clear and tinted.
- The hands-free lock in the recording pill now uses the system's lock symbol.
- Smaller download: debug information is no longer included in the app.

## 0.1.0

The first release of Sotto: hold a key, speak, let go, and clean text lands at your cursor in any Mac app.

- On-device speech and clean-up by default: free, private, and works offline (macOS 26 or later).
- Optional cloud engines (Groq, Gemini, OpenAI, Deepgram), with your Mac as the fallback.
- Styles per app, voice commands ("Sotto, make this more formal"), and custom words.
- Runs on Apple silicon and Intel, macOS 14 or later.
