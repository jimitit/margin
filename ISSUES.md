# Findings and retests
- Cold concurrent SwiftPM probe overlapped prototype edits. Use serialized builds. Sandbox denied global caches and iconutil failed inside sandbox. Normal local toolchain resolved both.
- Swift Testing background pasteboard access produced a promise warning. Moved test to main actor. Invalid RTF exposed a missing synthesized UTF16 representation. Use valid RTF and tolerate only a redundant UTF16 flavor if plain text exists. macOS coalesces string and RTF board reads, so verify bytes per item.
