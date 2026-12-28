# Margin

![macOS 14+](https://img.shields.io/badge/macOS-14%2B-24292f)
[![Universal DMG 854.432 KB](https://img.shields.io/badge/Universal_DMG-854.432_KB-09695c)](https://github.com/jimitit/margin/releases/download/v0.1.1/Margin.dmg)
[![Idle RAM 16.1875 MiB](https://img.shields.io/badge/Idle_RAM-16.1875_MiB-09695c)](#why-margin)
[![Zero Dependencies](https://img.shields.io/badge/Zero_Dependencies-24292f)](Package.swift)
[![MIT License](https://img.shields.io/badge/MIT_License-24292f)](LICENSE)
[![Latest Release](https://img.shields.io/github/v/release/jimitit/margin?label=Latest%20Release&color=09695c)](https://github.com/jimitit/margin/releases/latest)

**Fix grammar or rewrite selected text with Claude, right where you’re writing.** Select a sentence, press **⌃⌥R**, then press **1** to fix it in place. Working from a PDF or a read-only page? Copy the result instead.

[**Download Margin.dmg**](https://github.com/jimitit/margin/releases/latest/download/Margin.dmg) · Apple silicon and Intel · macOS 14+ · [Installation guide](#install--gatekeeper)

<p>
  <img src="docs/images/rewrite-light.png" width="48%" alt="Rewrite choices in light mode">
  <img src="docs/images/rewrite-dark.png" width="48%" alt="Rewrite choices in dark mode">
</p>

## Why Margin

The entire universal download fits in **under 1 MB**. Margin runs in the menu bar and uses your own API key.

| Footprint | Measured size or usage |
| --- | --- |
| Universal `Margin.dmg` | **854.432 KB** · 854,432 bytes |
| Universal `Margin.app` | **1,264.134 KB** · 1,264,134 bytes |
| Apple silicon · arm64 | 657.926 KB app · 561.488 KB executable |
| Intel · x86_64 | 682.150 KB app · 585.712 KB executable |
| Idle memory | **16.1875 MiB** physical footprint · 32.58 MiB resident (RSS) |
| Idle CPU | **0.0%** median · 0.0–0.1% observed |
| Implementation | 100% native Swift · AppKit + SwiftUI · zero Electron · zero third-party packages |

<details>
<summary>How we measured</summary>

Sizes use 1 KB = 1,000 bytes. App sizes sum the files inside the v0.1.1 bundle. Single-architecture measurements use copies of the same bundle with the executable thinned using `lipo`.

Idle figures are medians of five samples from the installed click-fix build on an Intel Mac running macOS 26.7.3. We used `proc_pid_rusage` for physical footprint and RSS and `ps` for CPU. Memory and CPU vary with activity and hardware.

</details>

## Features

- **Edit in place or copy.** Replace text in supported editors. On read-only pages and PDFs, review the rewrite and copy it.
- **Three ways to start.** Use **⌃⌥R**, right-click → **Services → Rewrite with Margin**, or click the optional floating pencil. Exclude individual apps in Settings.
- **Review the changes.** Choose a concise rewrite, a client-ready message, a shorter version or your own instruction. See additions and deletions inline, then press Space to read the clean version.
- **Choose your provider.** Bring your own Anthropic key for Claude Sonnet 5.5 or use OpenRouter. Margin stores each key in macOS Keychain.

<p>
  <img src="docs/images/diff.png" width="372" alt="Inline diff with removed words struck through and additions underlined">
  <img src="docs/images/trigger.png" width="120" alt="Floating pencil button shown after selection">
</p>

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
  <img src="docs/images/settings.png" width="43%" alt="Provider, model, shortcut and excluded apps in Settings">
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
- When you run an edit, Margin sends the selected text and instructions directly to the Anthropic API by default. Choosing OpenRouter routes requests through OpenRouter. There is no Margin server.
- Selection capture can temporarily use the clipboard. **Copy** intentionally replaces its contents.
- Local diagnostics in `~/Library/Logs/Margin/capture.log` record capture metadata such as app bundle IDs, selection lengths and clipboard types. They exclude text, URLs and keys.

## Build from Source

With Xcode installed and its developer tools selected, run these commands from the checkout.

```sh
swift test
./build
open dist/Margin.app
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
