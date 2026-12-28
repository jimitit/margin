# Findings and retests
- Cold concurrent SwiftPM probe overlapped prototype edits. Use serialized builds. Sandbox denied global caches and iconutil failed inside sandbox. Normal local toolchain resolved both.
- Swift Testing background pasteboard access produced a promise warning. Moved test to main actor. Invalid RTF exposed a missing synthesized UTF16 representation. Use valid RTF and tolerate only a redundant UTF16 flavor if plain text exists. macOS coalesces string and RTF board reads, so verify bytes per item.
- Cold release cache warm-up was invalidated by source changes. Switched to Xcode scratch path and serial builds.
- Initial build rejected grouped @Published properties. Split them. Grammar compared trimmed response to untrimmed line count, rejecting a Gujarati fixture with trailing newline. Compare trimmed counts before restoring margins.
- First verify process hit a trap during capture. LLDB reproduced in the asynchronous verification task and also emitted system linkd connection errors under debugger. Re-enabled SwiftUI intrinsic size before bitmap allocation.

## Round 1
Designer review, weakest ten in order
1. Split phrases 2. drifting picker edges 3. ambiguous instant hint 4. unsigned positive delta 5. misleading live wait label 6. unclear block terms 7. hidden custom focus 8. insensitive shortcut wording 9. uncertain Change affordance 10. switch still animating.
First-use review. I couldn't jump to the custom field. Service settings offered a dead clipboard path. The waiting state implied a network call in demo mode.
Changes for r2 group spaces with words, grid-align pickers, name replacement, sign deltas, describe demo, label ID matching, support Tab, handle Off, label Change, settle switch and disable nested clipboard edits. r1 leaks reported 286 allocations (14,272 bytes), collect detail next.

## Round 2
Designer. 1. Clipped blocklist 2. switch alignment 3. double space after deletion 4. strikeout density 5. no clean reading 6. generic copy title 7. implicit clipboard overwrite 8. long delta 9. small preview controls 10. grammar action inaccurate on clipboard.
First use. Tab reached the instruction field. I need to see exactly what will paste and understand why Copy appears. R3 adds a clean reading toggle, multi-line list, clearer copy disclosure, contextual action, tighter spacing and a service callback check. Repeated leak count matches r1.

## Round 3
Designer. 1. +1 chars 2. +0 noise 3. struck trailing spaces 4. underlined blanks 5. densely packed exclusions 6. lack of reset 7. subtle failure heading 8. small eye hit area 9. no shortcut for clean preview 10. setup placeholder lacks example.
First use. I wanted to toggle reading without the mouse, restore default exclusions and know whether an error meant my text had changed. R4 adds Space, a larger target, readable default exclusions and reset, meaningful error titles and cleaner deltas. Keep provider-neutral setup hint to avoid real credential examples.

## Round 4
Designer. 1. Excess blocklist height 2. inconsistent example separator 3. no field summary for clipboard 4. generic empty heading 5. all errors share heading 6. lengthy AX explanation 7. clean toggle discoverability 8. tab naming 9. keyboard hints in custom field 10. close hit target.
First use. Setup and first edit make sense. I wanted a way to identify the copied passage before sharing, and wondered about Services when welcome is open. R5 adds a one-line preview, adapts those labels and hit areas and permits the first service invocation. Recheck clipboard revision and field before paste. Permission checks now also inspect AX secure roles during Services when available.

## Round 5
Designer. 1. Large diff opens on deleted wall 2. cropped scroll edge 3. tiny toggle 4. light clipboard preview 5. demo sample repetition 6. no clean state hint on long text 7. service-only clipboard affordance 8. overly wide body at full length 9. excessive long delta risk 10. field preview truncation.
First use. I can identify the clipboard source now, but the 10,000-character example shows only struck text until I scroll. Start long passages in clean reading mode and explain Space. Keep the source preview to one line for privacy. Preserve scroll and resizing. Apple form controls stay native.
Protocol review also caught that disabled thinking is model-specific. R6 needs request fixture corrections.

## Round 6
Designer recheck, ordered by remaining sensitivity. 1. Long scroll crop 2. preview density 3. copy disclosure wrapping 4. light-mode secondary contrast 5. key form size 6. settings height 7. sample brevity 8. word-level punctuation 9. Space hint visibility 10. button contrast over variable hosts. The long preview now opens on the edited result and displays its Space hint. Reviewed all 27 final captures together. No new blocking visual flaw observed.
First use. Welcome explains how to start, the copy source is visible before running a preset, failure states retain the original and the keyboard route works. Host-specific discoverability and true permission prompts remain manual.

## Open verification limits
- Fresh idle RSS is over the aspirational target. Lazy construction reduced the LaunchServices sample from 23,892 to 21,176 KiB. Physical footprint is lower. Peak/post-capture overhead includes SwiftUI, text layout and bitmap work.
- Direct executable launch, LaunchServices launch and an independent minimal AppKit control all show three XPC cycles in the system shortcut daemon interface. See README for byte counts. No code in this project creates an XPC connection. No system changes attempted. LLDB also reported linkd connection errors in the initial probe. The successful runs had no application errors on stderr. No claim of an entirely clean system console.
- Tests use AppKit events and action invocation, including programmatic state injection. They do not prove every physical mouse target, full-screen focus, real app undo, dictation, VoiceOver speech or paid service behavior. See NEEDS_HUMAN.md.
