# Margin

Margin is a native menu-bar utility for fixing selected text immediately or reviewing a rewrite at the pointer before it goes back into the editor.

## Install on macOS 14 or later

With a Swift 5.10+ toolchain and a writable Applications folder, run from the checkout

```sh
./build && ditto dist/Margin.app /Applications/Margin.app && open /Applications/Margin.app
```

The build is native to this Mac and ad-hoc signed. No account, package dependencies or background server. The default shortcut **⇧⌘R** can override Reload or another host action. Change it from the three-line menu-bar mark or turn it off.

- On first launch choose **Set up API key**. Paste an Anthropic key into the secure field and save to Keychain. To use OpenRouter, first select it in Settings and add its own key. The two entries use the Keychain service `in.jimit.Margin`. Remove them in Keychain Access.
- In System Settings → Keyboard → Keyboard Shortcuts → Services, enable **Rewrite with Margin** under Text if necessary. Reopen the editor, highlight editable text, right-click → Services → Rewrite with Margin. The app menu also exposes Services in supporting hosts. No Accessibility grant is required for this path.
- For the shortcut or optional selection button, add the installed app in Privacy & Security → Accessibility and relaunch. The button appears on mouse-up in supported apps. Edit the comma-separated bundle ID fragments to change its exclusions. Secure input and known password managers are separately guarded.
- Without permission or in an editor with incomplete selection support, copy a passage, open Margin → Edit clipboard, then Copy the result and paste with ⌘V. This explicit Copy replaces your clipboard.

## Use

Press **1** for immediate grammar correction, **2** for clean team prose, **3** for client wording or **4** to shorten. Tab to type an instruction. Strikeout marks removals and underline marks additions. Use the eye for a clean read. Return accepts, Tab changes the edit, Escape cancels. Use the host’s ⌘Z to undo a paste where supported.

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

## Limits

Normal edits send selected text and the instruction to the chosen provider. No local history or text logs. Network requests use ephemeral sessions. Literal masking protects common handles, URLs and code, but is not anonymization. The model can still make mistakes. Only send text you can share. API calls may incur charges. Provider model availability and thinking controls vary.

Margin returns plain text. Hosts decide whether to expose Services, support native undo, retain rich styling, or allow reading a selection. The shortcut checks the host, field, selection range and text before posting Paste. It temporarily writes plain text to the system clipboard and restores readable representations after 550 ms unless another copy intervenes. Clipboard managers may observe the edit. Slow or unusual editors can miss the paste. Promised or inaccessible data can require manual Copy. See [manual checks](NEEDS_HUMAN.md).
