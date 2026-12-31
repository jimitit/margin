# Margin

![macOS 14+](https://img.shields.io/badge/macOS-14%2B-24292f)
[![Universal DMG · Tiny (874 KB)](https://img.shields.io/badge/Universal_DMG-Tiny_%28874_KB%29-09695c)](https://github.com/jimitit/margin/releases/download/v0.2.0/Margin.dmg)
[![Idle RAM 11.03 MiB](https://img.shields.io/badge/Idle_RAM-11.03_MiB-09695c)](#why-margin)
[![On-device speech](https://img.shields.io/badge/Speech-TinyASR-09695c)](Notices/Voice.txt)
[![MIT License](https://img.shields.io/badge/MIT_License-24292f)](LICENSE)
[![Latest Release](https://img.shields.io/github/v/release/jimitit/margin?label=Latest%20Release&color=09695c)](https://github.com/jimitit/margin/releases/latest)

**Fix grammar or rewrite selected text with Claude or DeepSeek, right where you’re writing.** Select a sentence, press **⌃⌥R**, then press **1** to fix it in place. Working from a PDF or a read-only page? Copy the result instead.

[**Download Margin.dmg**](https://github.com/jimitit/margin/releases/latest/download/Margin.dmg) · Apple silicon and Intel · macOS 14+ · [Installation guide](#install--gatekeeper)

The screenshots show the current `main` build. The **v0.2.0** download predates voice commands. [Build from source](#build-from-source) to try them.

<p>
  <img src="docs/images/rewrite-light.png" width="48%" alt="Light mode Rewrite panel with the microphone, Auto language picker and four presets">
  <img src="docs/images/rewrite-dark.png" width="48%" alt="Dark mode Rewrite panel with the microphone, Auto language picker and four presets">
</p>

## Voice commands

Select text and say “Make it shorter” to preview a rewrite. To translate a spoken phrase without selecting text, choose **Speak → English** from the menu bar.

<p>
  <img src="docs/images/voice-rewrite.png" width="48%" alt="Margin shows the spoken instruction Make it shorter above an inline diff with Copy and Replace buttons">
  <img src="docs/images/speak-english.png" width="48%" alt="Speak to English listening for a phrase, with an option to click to finish">
</p>

### Set up voice

On first launch Margin starts downloading English, Hindi and Gujarati, plus
TinyLID and Silero for language and speech detection (about 110 MB total).
Untick languages you don't need or choose **Skip**. Use **Settings → Language packs**
to add or remove languages. The files come from the official TinyASR and Silero
repositories listed in the [voice notices](Notices/Voice.txt). Margin verifies
the SHA-256 pins in `Models.sha256` before caching and loading files from
`~/Library/Application Support/Margin/models`.

If you skipped a pack, click the mic or hold Space to download it. Auto can
identify a missing language after you speak and prompt you to download it.
You can cancel a transfer. Click or hold again after it finishes to start a new
recording. Downloads never use your microphone. Text editing works without packs.

<details>
<summary>See the first download and a Gujarati voice command</summary>

<p>
  <img src="docs/images/voice-setup.png" width="50%" alt="First launch downloading English with English, Hindi and Gujarati selected and a Skip button">
  <img src="docs/images/voice-gujarati.png" width="45%" alt="Margin recognizes the Gujarati command હિન્દીમાં અનુવાદ કરો, meaning Translate into Hindi">
</p>

</details>

### Speak a command

Select text, press **⌃⌥R** and click the mic once. Margin stops on a pause.
You can click again to finish or hold **Space** and release it instead. Use **Esc**
to cancel or **Tab** to type. Grant microphone access on first use and try again.
Auto detects English, Hindi and Gujarati locally. For a short or mixed-language
phrase, pick a language manually if Auto gets it wrong.

- **Meaning** — Ask “What does this mean in English?” or “આનો અંગ્રેજીમાં અર્થ શું થાય?”
  Margin can interpret Gujarati or Hindi written in Latin letters. The explanation
  appears in a copy-only panel.
- **Translate your speech** — Open Margin in the menu bar and choose **Speak → English**.
  Say the phrase itself in Gujarati or Hindi. Margin sends the transcript for translation
  and shows English text you can copy. You can also use the shortcut without a selection.
- **Rewrite** — Try “make it shorter”, “व्याकरण ठीक करो” or “હિન્દીમાં અનુવાદ કરો”.
  Margin shows the transcript before dispatch. Exact grammar commands retain immediate
  replacement for editable text. Other edits follow the existing review or copy flow.

Margin prefers the Mac’s built-in microphone if available. This leaves earbud playback
and the system input setting alone. Choose **Microphone → System default** in Margin
if you want to use a headset mic. If you switch inputs mid-command, cancel and retry.

TinyASR processes microphone audio in memory on this Mac, with a 20-second limit
per hold. Margin never uploads or saves the recording. Your configured provider receives the selected text and instruction for an edit,
or the spoken text for direct translation. Speech recognition uses only the local cache.

## Why Margin

The published v0.2.0 universal download fits in **under 1 MB**. Margin runs in the menu bar and uses your own API key.

| Footprint | Measured size or usage |
| --- | --- |
| Universal `Margin.dmg` | **874 KB** · 873,883 bytes |
| Universal `Margin.app` | **1,314 KB** · 1,313,878 bytes |
| Apple silicon · arm64 | 691 KB app (691,286 bytes) · 595 KB executable (594,848 bytes) |
| Intel · x86_64 | 699 KB app (699,190 bytes) · 603 KB executable (602,752 bytes) |
| Idle memory | **11.03 MiB** physical footprint · 28.13 MiB resident (RSS) |
| Idle CPU | **0.1%** median · 0.0–0.1% observed |
| Implementation | 100% native Swift · AppKit + SwiftUI · zero Electron · zero third-party packages |

<details>
<summary>How we measured</summary>

Sizes use 1 KB = 1,000 bytes. App sizes sum the files inside the v0.2.0 bundle. Single-architecture measurements use copies of the same bundle with the executable thinned using `lipo`.

Idle figures are medians of five samples from the installed v0.2.0 build on an Intel Mac running macOS 26.7.3. We used `proc_pid_rusage` for physical footprint and RSS and `ps` for CPU. Memory and CPU vary with activity and hardware.

</details>

## Features

- **Edit in place or copy.** Replace text in supported editors. On read-only pages and PDFs, review the rewrite and copy it.
- **Three ways to start.** Use **⌃⌥R**, right-click → **Services → Rewrite with Margin**, or click the optional floating pencil. Exclude individual apps in Settings.
- **Review the changes.** Choose a concise rewrite, a client-ready message, a shorter version or your own instruction. See additions and deletions inline, then press Space to read the clean version.
- **Choose your provider.** Use Claude Sonnet 5.5 through Anthropic or OpenRouter, or connect directly to DeepSeek. Bring your own key for each provider. Margin stores them separately in macOS Keychain.

<p>
  <img src="docs/images/diff.png" width="372" alt="Inline diff with removed words struck through and additions underlined">
  <img src="docs/images/trigger.png" width="120" alt="Floating pencil button shown after selection">
</p>

### Using DeepSeek

Select **DeepSeek** in the setup guide, enter your DeepSeek API key and click **Test Fix Grammar**. To change models, open Margin in the menu bar and edit **Model**. The default is `deepseek-chat`. You can enter `deepseek-reasoner` or any model ID available to your DeepSeek account. Your Claude model stays unchanged.

DeepSeek [announced the retirement of the two legacy names](https://api-docs.deepseek.com/updates/). Margin sends the selected name first. If DeepSeek rejects a legacy name as unavailable, Margin retries once with [`deepseek-flash`](https://api-docs.deepseek.com/quick_start/pricing), with thinking off for chat and on for reasoner. Custom model IDs are sent as entered.

## Install & Gatekeeper

1. [Download Margin.dmg](https://github.com/jimitit/margin/releases/latest/download/Margin.dmg), open it and drag **Margin** to **Applications**.
2. Open Margin from Applications. This build is ad-hoc signed and unnotarized. If Gatekeeper blocks it, verify you trust the download before using [System Settings → Privacy & Security → Open Anyway](https://support.apple.com/en-us/102445).
3. Allow Accessibility for the shortcut and in-place editing, or skip it to use Services and copy the result.
4. Choose a provider, paste your key and click **Test Fix Grammar**. This sends the editable sample to your provider and saves the key on success. API charges may apply.

Click the menu bar icon to change shortcuts, enable **Show button after selection** or reopen **Setup guide…**.

<details>
<summary>See the setup guide and settings</summary>

<p>
  <img src="docs/images/onboarding.png" width="50%" alt="Setup guide in offline demo mode">
  <img src="docs/images/settings.png" width="43%" alt="Settings with microphone selection, installed language packs, shortcut, excluded apps and Speak to English">
</p>

</details>

## Shortcuts

Open Margin with **⌃⌥R** (Control–Option–R) or right-click → **Services → Rewrite with Margin**. If the service is missing, enable it under System Settings → Keyboard → Keyboard Shortcuts → Services → Text.

| Key | Action |
| --- | --- |
| **1** | Fix grammar immediately in an editable field |
| **2** | Make the writing clear and concise |
| **3** | Prepare a client-facing version |
| **4** | Shorten the text |
| **Tab** | Add your own instruction or return from the preview |
| **Space** | Switch between changes and clean text |
| **Return** | Replace editable text or copy a read-only result |
| **⌘C** / **Esc** | Copy the result or dismiss Margin |

## Privacy

- Margin stores each provider’s API key in macOS Keychain.
- When you run an edit, Margin sends the selected text and instructions directly to the Anthropic API by default. Choosing OpenRouter routes requests through OpenRouter. Choosing DeepSeek sends requests directly to `api.deepseek.com`. There is no Margin server.
- Selection capture can temporarily use the clipboard. **Copy** intentionally replaces its contents.
- Local diagnostics in `~/Library/Logs/Margin/capture.log` record capture metadata such as app bundle IDs, selection lengths and clipboard types. They exclude text, URLs and keys.

## Build from Source

Use Xcode and Rust 1.95.0 with both macOS targets installed. The native build
uses vendored source and runs Cargo offline. Generate the three test WAVs locally
with the Samantha and Lekha system voices. Keep that output private under `.build`.
The app build needs neither the test voices nor the WAVs. Before running speech
tests, finish setup with all three languages or set `MARGIN_TEST_MODELS` to a
directory containing all five verified files.

```sh
rustup target add x86_64-apple-darwin aarch64-apple-darwin
./prepare-voice
./build
open dist/Margin.app
# After setup finishes
./voice-fixtures
swift test
```

Run `./package-dmg` to build a universal `dist/Margin.dmg`. Local builds use ad-hoc signing unless you set `SIGN_IDENTITY`.

<details>
<summary>Signing and notarization</summary>

For Developer ID distribution, replace the example identity and [notarytool profile](https://developer.apple.com/documentation/security/customizing-the-notarization-workflow).

```sh
SIGN_IDENTITY='Developer ID Application: Your Name (TEAMID)' ./package-dmg && xcrun notarytool submit dist/Margin.dmg --keychain-profile MarginNotary --wait
```

After Apple returns **Accepted**, run `xcrun stapler staple dist/Margin.dmg && xcrun stapler validate dist/Margin.dmg`.

</details>

## Contributing & License

[Report a bug or suggest a feature](https://github.com/jimitit/margin/issues/new/choose) · [Contributing guide](CONTRIBUTING.md)

[MIT License](LICENSE) © 2026 Jimit Shah
