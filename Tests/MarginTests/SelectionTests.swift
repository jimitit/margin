import Carbon
import Cocoa
import Testing

@testable import Margin

@Test func optionalAXRange() throws {
  #expect(Selection(nil, range: nil) == nil)
  #expect(Selection("", range: nil) == nil)
  for range: CFRange? in [nil, CFRange(location: 0, length: 0), CFRange(location: -1, length: 2)] {
    let ax = try #require(Selection("👋 team", range: range))
    #expect(ax.range == nil)
    #expect(ax.matches(nil, sameField: false))
    #expect(ax.matches(Selection("👋 team", range: nil), sameField: false))
    #expect(!ax.matches(Selection("different", range: nil), sameField: true))
  }
}

@Test func rangedTargetStillRequiresSelection() throws {
  let original = try #require(Selection("hi", range: CFRange(location: 5, length: 2)))
  #expect(original.matches(original, sameField: true))
  #expect(!original.matches(original, sameField: false))
  #expect(!original.matches(nil, sameField: true))
  #expect(!original.matches(Selection("hi", range: nil), sameField: true))
  #expect(
    !original.matches(Selection("hi", range: CFRange(location: 4, length: 2)), sameField: true))
}

@Test func fallbackRequiresLiveFrontmostHost() {
  #expect(Focus.accepts(pid: 42, front: 42, terminated: false, secure: false))
  #expect(!Focus.accepts(pid: 42, front: 43, terminated: false, secure: false))
  #expect(!Focus.accepts(pid: 42, front: nil, terminated: false, secure: false))
  #expect(!Focus.accepts(pid: 42, front: 42, terminated: true, secure: false))
  #expect(!Focus.accepts(pid: 42, front: 42, terminated: false, secure: true))
}

@MainActor @Test func delayedCopyRestoresClipboard() async {
  let board = NSPasteboard.withUniqueName()
  defer { board.releaseGlobally() }
  board.setString("original", forType: .string)
  let version = board.changeCount
  let stale = await captureCopy(on: board) { true }
  #expect(stale == nil)
  #expect(board.changeCount == version)
  let selection = await captureCopy(on: board) {
    DispatchQueue.main.asyncAfter(deadline: .now() + 0.03) {
      board.clearContents()
      board.setString("Slack selection", forType: .string)
    }
    return true
  }
  #expect(selection?.text == "Slack selection")
  #expect(board.string(forType: .string) == "original")
}

@Test func syntheticEventsAreCommandOnly() throws {
  for key in [kVK_ANSI_C, kVK_ANSI_V] {
    let pair = try #require(CommandKey(key))
    #expect(pair.down.flags == .maskCommand)
    #expect(pair.up.flags == .maskCommand)
    #expect(pair.down.getIntegerValueField(.keyboardEventKeycode) == Int64(key))
  }
}

@MainActor @Test func nonTextCopyRestoresAndCompetingCopyWins() async {
  let board = NSPasteboard.withUniqueName()
  defer { board.releaseGlobally() }
  board.setString("original", forType: .string)
  let type = NSPasteboard.PasteboardType("in.jimit.Margin.test")
  let nonText = await captureCopy(on: board) {
    board.clearContents()
    board.setData(Data([42]), forType: type)
    return true
  }
  #expect(nonText == nil)
  #expect(board.string(forType: .string) == "original")
  let competing = await captureCopy(on: board) {
    board.clearContents()
    board.setData(Data([42]), forType: type)
    DispatchQueue.main.asyncAfter(deadline: .now() + 0.07) {
      board.clearContents()
      board.setString("new copy", forType: .string)
    }
    return true
  }
  #expect(competing == nil)
  #expect(board.string(forType: .string) == "new copy")
}
