import Cocoa
import Testing

@testable import Margin

@Test func blankAXPlaceholderFallsThroughToKeyboardCapture() {
  for value in [" ", "\n", "\t", "\u{00a0}", "\u{200b}", "\u{feff}", " \u{200d}\n"] {
    #expect(Selection.usable(value) == nil)
    #expect(Selection(value, range: CFRange(location: 0, length: 1)) == nil)
  }
  for text in ["x", "  • One\n  • Two\n", "👩‍💻", "નમસ્તે"] {
    #expect(Selection.usable(text) == text)
  }
}

@MainActor @Test func docsCopyIgnoresWhitespaceUntilPlainTextArrives() async {
  let board = NSPasteboard.withUniqueName()
  defer { board.releaseGlobally() }
  board.setString("prior", forType: .string)
  let bullets = "• One\n• Two"
  let selection = await captureCopy(on: board) {
    board.clearContents()
    board.setString(" ", forType: .string)
    DispatchQueue.main.asyncAfter(deadline: .now() + 0.08) {
      board.setString(bullets, forType: .string)
    }
    return true
  }
  #expect(selection?.text == bullets)
  #expect(board.string(forType: .string) == "prior")
}

@Test func diagnosticsBoundSizeAndRedactCustomTypes() {
  let names = CaptureLog.types([
    "public.html", "private-value", "public.utf8-plain-text", "org.chromium.web-custom-data",
  ])
  #expect(names == "public.html,public.utf8-plain-text,org.chromium.web-custom-data,other")
  let old = Data(String(repeating: "previous entry\n", count: 3000).utf8)
  let next = CaptureLog.bounded(old, adding: Data("new entry\n".utf8))
  #expect(next.count <= CaptureLog.limit)
  #expect(String(decoding: next, as: UTF8.self).hasPrefix("previous entry\n"))
  #expect(String(decoding: next, as: UTF8.self).hasSuffix("new entry\n"))
}

@Test func docsCopyPreservesLineBreaksWithoutWeakeningRevalidation() throws {
  let clipboard = "• First\n• ગુજરાતી\n"
  let ax = "• First• ગુજરાતી\n"
  #expect(Selection.docsCopyMatches(clipboard, observed: ax))
  #expect(!Selection.docsCopyMatches(clipboard, observed: "• First• Different\n"))
  #expect(!Selection.docsCopyMatches(clipboard, observed: "• Fir\nst• ગુજરાતી\n"))
  #expect(!Selection.docsCopyMatches(clipboard, observed: "•First• ગુજરાતી\n"))
  let range = CFRange(location: 1, length: ax.utf16.count)
  let selection = try #require(Selection(ax, range: range))
  #expect(selection.matches(Selection(ax, range: range), sameField: true))
  #expect(!selection.matches(Selection(clipboard, range: range), sameField: true))
}
