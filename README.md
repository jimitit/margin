# Margin

Fix grammar or rewrite selected text without leaving your Mac app. Margin lives in the menu bar, replaces text in supported editors, and lets you copy a rewrite from read-only pages and PDFs.

Native Swift and AppKit with SwiftUI. About 500–600 KB of executable code per architecture, with no Electron or third-party packages. Bring your own Anthropic API key for Claude Sonnet 5.5, or choose OpenRouter.

[**Download Margin.dmg**](https://github.com/jimitit/margin/releases/latest/download/Margin.dmg) · macOS 14+ · Apple silicon and Intel · [MIT](LICENSE)

<p>
  <img src="docs/images/rewrite-light.png" width="372" alt="Margin rewrite bar in light mode">
  <img src="docs/images/rewrite-dark.png" width="372" alt="Margin rewrite bar in dark mode">
</p>

## Get started

1. Open the disk image and drag **Margin** to **Applications**.
2. Launch Margin and follow the setup guide. Allow Accessibility for the shortcut and in-place editing, or skip it to use Services and copy the result.
3. Enter your key and choose **Test Fix Grammar**. The test sends an editable sample to your provider and saves the key on success. Provider charges may apply.

**Gatekeeper** · This release is ad-hoc signed and unnotarized. If blocked, verify you trust the download before using [System Settings → Privacy & Security → Open Anyway](https://support.apple.com/en-us/102445).

<details>
<summary>Preview the setup guide in offline demo mode</summary>

<img src="docs/images/onboarding.png" width="436" alt="Setup guide with Accessibility, API key and a sample grammar test">

</details>

## Rewrite a selection

Press **⌃⌥R** (Control–Option–R) or right-click selected text and choose **Services → Rewrite with Margin**. If the service is missing, enable it in System Settings → Keyboard → Keyboard Shortcuts → Services → Text.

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

<img src="docs/images/diff.png" width="372" alt="Inline preview with deletions struck through and additions underlined">

### Optional floating button

<img src="docs/images/trigger.png" width="120" alt="Floating Margin button on a light background">

Enable **Show button after selection** in the menu bar to open the rewrite bar with a click. Exclude apps by bundle ID. Reopen **Setup guide…** from the same panel to test a key or change launch at login.

<img src="docs/images/settings.png" width="372" alt="Margin settings with provider, model, shortcut and app exclusions">

## Privacy

- Margin stores each provider’s API key in macOS Keychain.
- When you run an edit, Margin sends the selected text and instructions directly to the Anthropic API by default. Choosing OpenRouter routes requests through OpenRouter. There is no Margin server.
- Selection capture can temporarily use the clipboard. **Copy** intentionally replaces its contents.
- Local diagnostics in `~/Library/Logs/Margin/capture.log` record capture metadata such as app bundle IDs, selection lengths and clipboard types. They exclude text, URLs and keys.

## Build from source

With Xcode installed and its developer tools selected, run these commands from the checkout.

```sh
swift test
./build
open dist/Margin.app
```

Run `./package-dmg` to build a universal `dist/Margin.dmg`. Local builds use ad-hoc signing unless you set `SIGN_IDENTITY`.

For Developer ID distribution, replace the example identity and [notarytool profile](https://developer.apple.com/documentation/security/customizing-the-notarization-workflow).

```sh
SIGN_IDENTITY='Developer ID Application: Your Name (TEAMID)' ./package-dmg && xcrun notarytool submit dist/Margin.dmg --keychain-profile MarginNotary --wait
```

After Apple returns **Accepted**, run `xcrun stapler staple dist/Margin.dmg && xcrun stapler validate dist/Margin.dmg`.
