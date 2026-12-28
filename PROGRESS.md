# Margin • build log

## Preflight
- Empty branch dispatch/swift-claude-rewriter. Intel Mac, macOS 26.7.3 (25G342), 53 GiB free.
- swift --version and SwiftPM 6.3.3. Default xcodebuild selects Command Line Tools and fails. DEVELOPER_DIR=/Applications/Xcode.app/Contents/Developer yields Xcode 26.5 (17F42) with sandbox FSEvents warnings. No system changes.
- screencapture and leaks installed. Prefer a running app's NSView bitmap capture to avoid desktop data. No GNU timeout, using a process alarm.
- Direct CLT XCTest import unavailable. Swift Testing via SwiftPM with normal compiler cache access chosen after sandbox cache failure. First probe wait expired during cold compilation. Removed unnecessary XCTest import, built Probe.app, open -n -W --args --mock-api succeeded and exited with 600×200 PNG.

## Phase 1
- Compared documented tools, sketched 22 interactions, selected Services plus AX. Valid plist, launched mock provider prototype with permission check, isolated pasteboard and cancellation test. Host registration still needs live host confirmation.

## Phase 2
- Rendered three AppKit directions and chose the first after visual comparison. Generated ICNS.

## Phase 3
- Added literal protection, Messages and OpenRouter codecs, deterministic provider, word diff, Keychain and AX range checks.
- Integrated keyboard palette, chip, status settings, Keychain form and mock UI runner. Release build clean. Six suites of Swift Testing cases pass, 22 real panel captures and keyboard assertions completed in r1.

## Phase 4
- R1 UI passed after intrinsic sizing fix. Measured 461154 bundle bytes, 364560 executable, 0.264 s to status, 52244 KiB post-use RSS and 0.1% CPU. Leak scan needs investigation. Two review passes recorded in ISSUES.
- R2 passed 6 tests and full UI route including Tab focus. 68768 KiB, 0.2%, 25.2M physical footprint. Inspected live picker, light palette and inline diff.
- R3 full UI pass including the actual synchronous Service method on a private board, 0.324 s, 67572 KiB, 0.1% CPU. Captured timer Sendable warnings to fix. The only roots in r2 were three LNDaemonApplicationInterface XPC connections.
- R4 zero compiler warnings and six passing tests. Replaced test timer captures with main run-loop selectors. Full Service, 23 captures, review toggling and cancellation passed. Bundle 488386 bytes, binary 391792, 0.259 s, 69068 KiB post-use, CPU 0.1%. LaunchServices idle baseline 23892 KiB, 0%, footprint 8392K, 279 reported leaks in macOS XPC even before a SwiftUI view opens.
- R5 8 tests passed. Canceled task, distinct mock presets and live 10000-char preview added. 493266 / 396672 bytes, 0.231 s, 71952 KiB and 0.1%, 288 allocations in XPC roots. Review identified long reading issue.
- R6 built the release with zero warnings and checked the ad-hoc signature and Info.plist. Nine Swift Testing tests passed in 1.171 s. All 27 final panel captures reviewed. Offline UI exercise finished in 10.702 s including programmed delays. App exited after inspection, relaunched through LaunchServices in idle test mode, then quit automatically. No real key, host selection or general clipboard used by the suite.
- Independent empty NSApplication baseline reproduced the leak roots on this machine. Metrics and known limitations recorded in README and ISSUES. Older renders archived under .proof/rounds. Final images are in .dispatch-screenshots/final. All commits are local.
