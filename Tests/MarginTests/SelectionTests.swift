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
  #expect(kVK_ANSI_C == 0x08)
  #expect(kVK_ANSI_V == 0x09)
  for key in [kVK_ANSI_C, kVK_ANSI_V] {
    let pair = try #require(CommandKey(key))
    #expect(pair.down.type == .keyDown)
    #expect(pair.up.type == .keyUp)
    #expect(pair.up.getIntegerValueField(.keyboardEventKeycode) == Int64(key))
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

@MainActor @Test func slowCanvasCopyRestoresOriginalWithoutRetry() async {
  let board = NSPasteboard.withUniqueName()
  defer { board.releaseGlobally() }
  board.setString("prior", forType: .string)
  let bullets = "• First item\n• Second item\n• ગુજરાતી"
  var retried = false
  let result = await captureCopy(
    on: board,
    retry: { _ in
      retried = true
      return false
    }
  ) {
    DispatchQueue.main.asyncAfter(deadline: .now() + 0.30) {
      board.clearContents()
      board.setString(bullets, forType: .string)
    }
    return true
  }
  #expect(result?.text == bullets)
  #expect(!retried)
  #expect(board.string(forType: .string) == "prior")
}

@MainActor @Test func menuRetryOnlyAfterUnchangedClipboard() async {
  let board = NSPasteboard.withUniqueName()
  defer { board.releaseGlobally() }
  board.setString("existing", forType: .string)
  var attempts = 0
  let result = await captureCopy(
    on: board,
    retry: { revision in
      #expect(revision == board.changeCount)
      attempts += 1
      DispatchQueue.main.asyncAfter(deadline: .now() + 0.06) {
        board.clearContents()
        board.setString("menu selection", forType: .string)
      }
      return true
    }
  ) { true }
  #expect(attempts == 1)
  #expect(result?.text == "menu selection")
  #expect(board.string(forType: .string) == "existing")
}

@Test func physicalModifiersSettleBeforeDispatch() async {
  var polls = 0
  await CommandKey.waitForRelease {
    polls += 1
    return polls == 1 ? [.maskCommand, .maskControl, .maskShift, .maskAlternate] : .maskCommand
  }
  #expect(polls == 2)
  polls = 0
  await CommandKey.waitForRelease {
    polls += 1
    return .maskAlternate
  }
  #expect(polls == 10)
}

@Test func docsEditorNeedsPasteEvidence() {
  #expect(
    SourceWindow.isDocsEditor("https://docs.google.com/document/u/1/d/example/edit?tab=t.0#heading")
  )
  #expect(!SourceWindow.isDocsEditor("https://docs.google.com/document/d/example/preview"))
  #expect(!SourceWindow.isDocsEditor("https://docs.google.com.example.org/document/d/example/edit"))
  for source in [SelectionSource.service, .accessibility, .commandCopy] {
    #expect(
      source.editable(
        trusted: true, role: "AXWebArea", settable: false, explicit: nil, canvasPaste: true)
        == (source == .commandCopy))
    #expect(
      !source.editable(
        trusted: true, role: "AXWebArea", settable: false, explicit: false, canvasPaste: true))
    #expect(
      !source.editable(
        trusted: true, role: "AXWebArea", settable: false, explicit: nil, canvasPaste: false))
  }
}
