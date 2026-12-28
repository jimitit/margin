# Engineering choices
- Margin is a plain-text tool. Use a synchronous NSServices provider with its own pasteboard and a bounded event loop while awaiting review. Only write after approval. Rich text styling is host dependent.
- Use AX selected text rather than synthetic Copy. Paste through the editor for native undo. Refuse a stale target or unreadable clipboard and offer explicit Copy. No background clipboard polling.
- Keep the app accessory-only. AppKit owns panels and keyboard events. SwiftUI owns their contents. No third-party code.
