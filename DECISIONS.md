# Engineering choices
- Margin is a plain-text tool. Use a synchronous NSServices provider with its own pasteboard and a bounded event loop while awaiting review. Only write after approval. Rich text styling is host dependent.
- Use AX selected text rather than synthetic Copy. Paste through the editor for native undo. Refuse a stale target or unreadable clipboard and offer explicit Copy. No background clipboard polling.
- Keep the app accessory-only. AppKit owns panels and keyboard events. SwiftUI owns their contents. No third-party code.
- OpenRouter is a fixed HTTPS switch, with a separate credential and no redirects. This avoids accidentally sending Anthropic credentials to another domain. Requested model IDs are supplied literally for Anthropic. [Thinking availability](https://platform.claude.com/docs/en/build-with-claude/thinking/turn-off) varies per model. No paid probe.
- Limit selection to 20,000 characters. Bound diff cost by replacing whole passages for large token products. URL, handle and code markers protect spelling, with conservative rejection when punctuation changes token boundaries.
- Retained SwiftUI despite post-use RSS above target. Native pickers, text input, adaptation to appearance and accessibility are worth their measurable cost. Keep the startup path independent of view construction. A full rewrite using only AppKit conflicts with the requested SwiftUI component.
- Use an ad-hoc signed bundle with LSUIElement. This keeps the menu-bar utility out of the Dock. The icon is in Finder. Install instructions are provided instead of copying to Applications during a repository-only run.
- The review passes are design and first-use walkthroughs by the implementer. No outside testers or third-party services saw app contents.
