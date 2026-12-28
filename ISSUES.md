# Findings and retests
- Cold concurrent SwiftPM probe overlapped prototype edits. Use serialized builds. Sandbox denied global caches and iconutil failed inside sandbox. Normal local toolchain resolved both.
- Swift Testing background pasteboard access produced a promise warning. Moved test to main actor. Invalid RTF exposed a missing synthesized UTF16 representation. Use valid RTF and tolerate only a redundant UTF16 flavor if plain text exists. macOS coalesces string and RTF board reads, so verify bytes per item.
- Cold release cache warm-up was invalidated by source changes. Switched to Xcode scratch path and serial builds.
- Initial build rejected grouped @Published properties. Split them. Grammar compared trimmed response to untrimmed line count, rejecting a Gujarati fixture with trailing newline. Compare trimmed counts before restoring margins.
- First verify process hit a trap during capture. LLDB reproduced in the asynchronous verification task and also emitted system linkd connection errors under debugger. Re-enabled SwiftUI intrinsic size before bitmap allocation.
