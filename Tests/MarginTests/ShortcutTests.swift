import Carbon
import Testing

@testable import Margin

@Test func shortcutBindings() {
  #expect(Shortcut.defaultIndex == 0)
  #expect(Shortcut.choices == ["⌃⌥R", "⌥⌘R", "⌃⌥M", "⇧⌘E", "Off"])
  let expected: [(Int?, Int)] = [
    (kVK_ANSI_R, controlKey | optionKey),
    (kVK_ANSI_R, optionKey | cmdKey),
    (kVK_ANSI_M, controlKey | optionKey),
    (kVK_ANSI_E, shiftKey | cmdKey),
    (nil, 0),
  ]
  for (binding, pair) in zip(Shortcut.bindings, expected) {
    #expect(binding.key == pair.0)
    #expect(binding.modifiers == pair.1)
    #expect(!(binding.key == kVK_ANSI_R && binding.modifiers == (shiftKey | cmdKey)))
  }
}

@Test func shortcutPreferenceMigration() {
  for (old, new) in [0, 1, 3, 0, 4].enumerated() {
    #expect(Shortcut.restoredIndex(old, legacy: true) == new)
    #expect(Shortcut.restoredIndex(old, legacy: false) == old)
  }
  for legacy in [true, false] {
    for value: Int? in [nil, -1, 5, Int.max] {
      #expect(Shortcut.restoredIndex(value, legacy: legacy) == 0)
    }
  }
}
