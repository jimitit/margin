# Margin

Margin is a native menu-bar utility for fixing selected text immediately or reviewing a rewrite at the pointer before it goes back into the editor.

## Install on macOS 14 or later

Open Margin.dmg, drag Margin to Applications and launch it there. If you launch from the disk image or Downloads, **Move to Applications** copies the app, registers Services and relaunches it. You can eject the disk image afterward.

With a Swift 5.10+ toolchain and a writable Applications folder, run from the checkout

```sh
./build && ditto dist/Margin.app /Applications/Margin.app && open /Applications/Margin.app
```

The build uses the local **Margin Dev** signing identity when available and falls back to ad-hoc signing when absent. Keep the same identity across rebuilds. Switching from an ad-hoc build may require granting Accessibility again.

The default shortcut **⌃⌥R** (Control + Option + R) avoids Hard Reload in Slack and browsers. Choose ⌃⌥R, ⌥⌘R, ⌃⌥M, ⇧⌘E or Off from the menu-bar settings. The previous default migrates automatically. Other saved shortcuts and Off keep their meaning.

- The setup guide opens automatically on a new install without a key. Reopen it anytime from the menu bar → **Setup guide…**. Choose Anthropic or OpenRouter, enter your key and try **Test Fix Grammar**. This sends the editable example to the selected provider and may incur usage charges. Success saves the key in macOS Keychain and displays the correction. If three seconds elapse, retry or use **Set API key…** in settings. Remove provider keys in Keychain Access under `in.jimit.Margin`.
- **Launch at login** is optional. If macOS requests approval, enable Margin in Login Items. Choose **Done — run in menu bar** to finish.
- In System Settings → Keyboard → Keyboard Shortcuts → Services, enable **Rewrite with Margin** under Text if necessary. Select text in an editor, web page, PDF or message, then right-click → Services → Rewrite with Margin. The app menu also exposes Services in supporting hosts. Without Accessibility permission, Services offers Copy only. Hosts decide whether their selection menus include Services.
- For the shortcut or optional selection button, choose **Allow Accessibility** and enable Margin in Privacy & Security → Accessibility. The guide checks for permission automatically. You can skip this for Services. The button appears on mouse-up in supported apps. Edit the comma-separated bundle ID fragments to change its exclusions. Secure input and known password managers are separately guarded.
- Without permission or in an editor with incomplete selection support, copy a passage, open Margin → Edit clipboard, then Copy the result and paste with ⌘V. This explicit Copy replaces your clipboard.

## Package a disk image

Run `./package-dmg` to build `dist/Margin.dmg` with Margin and an Applications shortcut. The default local signature is for development. For distribution, use a Developer ID Application certificate and a [notarytool Keychain profile](https://developer.apple.com/documentation/security/customizing-the-notarization-workflow). Replace the example identity and profile below.

```sh
SIGN_IDENTITY='Developer ID Application: Your Name (TEAMID)' ./package-dmg && xcrun notarytool submit dist/Margin.dmg --keychain-profile MarginNotary --wait
```

After Apple returns **Accepted**, run `xcrun stapler staple dist/Margin.dmg && xcrun stapler validate dist/Margin.dmg` before sharing. The Developer ID build enables hardened runtime and timestamps both signatures.

## Use

Press **1** for grammar correction, **2** for clean team prose, **3** for client wording or **4** to shorten. Tab to type an instruction. Strikeout marks removals and underline marks additions. Use the eye for a clean read. In an editable field, grammar fixes apply immediately. Other edits offer **Replace** with Return or **Copy** with ⌘C. Read-only selections always show a result for review, including grammar fixes. Press Return or ⌘C to copy it. Tab changes the edit and Escape cancels. Use the host’s ⌘Z to undo a paste where supported.

## Offline verification

```sh
./build
open -n dist/Margin.app --args --mock-api
```

Use a dummy key in demo setup. Mock mode makes no requests, uses sample substitutions and ignores saved settings. Quit the demo before running the repeatable tests below. Use a simple directory name for each capture run.

```sh
DEVELOPER_DIR=/Applications/Xcode.app/Contents/Developer swift test --scratch-path .proof/dev
python3 verify.py review
```

## Selection diagnostics

Margin records capture metadata in `~/Library/Logs/Margin/capture.log` (32 KiB maximum, older lines trimmed). This includes timestamps, capture stages, frontmost bundle ID, Accessibility trust, focused role, AX selection length, clipboard change counters and type names, and menu Copy status. Unknown clipboard types are grouped as other. No selected text, clipboard contents, document URLs or keys are logged.

## Limits

Normal edits send selected text and the instruction to the chosen provider. No local history or text logs. Network requests use ephemeral sessions. Literal masking protects common handles, URLs and code, but is not anonymization. The model can still make mistakes. Only send text you can share. API calls may incur charges. Provider model availability and thinking controls vary.

Margin returns plain text. Hosts decide whether to expose Services, support native undo, retain rich styling, or allow reading a selection. The shortcut first asks Accessibility for selected text. Only an explicit shortcut can send ⌘C. It does so when Accessibility has no usable text or the Google Docs canvas may have omitted line breaks. Margin gives held modifiers up to 150 ms to release. It polls for new clipboard text every 20 ms for about 400 ms. If the clipboard stays unchanged, it can retry once through the source app’s enabled Edit → Copy menu and wait another 400 ms. It restores the prior contents after capture. The mouse selection button uses Accessibility alone. Before pasting, Margin checks that the original app is still frontmost and verifies the source window and document when available. For a non-settable Google Docs canvas, Margin looks for an editing URL and an enabled native Paste command before offering Replace. It checks the field, range and text for ranged selections. Without a range, Margin compares text when available and otherwise relies on the original running app, so keep the same editor and selection active. It temporarily writes plain text to the system clipboard and restores readable representations after 280 ms unless another copy intervenes. Clipboard managers may observe the selection and edit. Slow or unusual editors can miss the paste. Promised or inaccessible data can require manual Copy. See [manual checks](NEEDS_HUMAN.md).

The default is `claude-sonnet-5-5`. Per [Anthropic's thinking guide](https://platform.claude.com/docs/en/build-with-claude/thinking/turn-off), Margin uses no upfront thinking on Sonnet 5.5, disables thinking on Haiku 5.5 and uses low effort on Sonnet 5.6, which always thinks. OpenRouter uses its own provider defaults. Space toggles clean reading. Passages longer than 1,200 characters start in that view. The selection limit is 20,000 characters.

## Measurements from the original ad-hoc build

On this Intel Mac running macOS 26.7.3, the ad-hoc signed release bundle totals 497,410 file bytes including the 400,816-byte executable. A mock idle launch through LaunchServices reached the menu-bar marker in 0.340 s including polling. Direct executable startup took 0.208 s. At three seconds, ps showed 21,176 KiB RSS (20.7 MiB) and 0.0% CPU. The physical footprint reported by leaks was 6,900 KiB. RSS exceeded the 20 MB target. After capturing 27 panels including the long diff, RSS was 89,064 KiB and CPU 0.1%.

The fresh run reported 287 allocations (14,256 bytes) and the full run 273 (13,696 bytes). All roots were three macOS LNDaemonApplicationInterface XPC cycles. A separate empty NSApplication reproduced three com.apple.linkd.autoShortcut cycles with 287 allocations (14,240 bytes). No Margin-specific root was identified. This is not a zero-leak result.
