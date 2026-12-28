# Contributing to Margin

For bugs, include your macOS version, Mac architecture, Margin version, source app and the steps that reproduce the problem. Use sample text and redact screenshots. Never post API keys, private documents or raw logs.

## Test a change

Use macOS 14 or later with Xcode and its developer tools selected. From your checkout, run the following.

```sh
swift test
./build
dist/Margin.app/Contents/MacOS/Margin --mock-api
```

Quit any other copy of Margin first to free the shortcut. Mock mode uses sample edits and accepts a dummy key. It makes no provider requests.

## Open a pull request

- Branch from `main` and keep the change focused.
- Add a regression test for a bug fix. For interface changes, include light and dark screenshots with sample text.
- Describe what changed and how you verified it. Mention any untested apps or architectures.
- Keep signing credentials, build artifacts and local diagnostics out of Git.
