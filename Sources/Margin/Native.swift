import Cocoa

final class Palette: NSPanel {
  static func trigger() -> Palette { Palette(acceptsKeyboard: false) }
  private let acceptsKeyboard: Bool
  override var canBecomeKey: Bool { acceptsKeyboard }
  init(acceptsKeyboard: Bool = true) {
    self.acceptsKeyboard = acceptsKeyboard
    super.init(
      contentRect: .zero, styleMask: [.borderless, .nonactivatingPanel], backing: .buffered,
      defer: false)
    level = .floating
    isOpaque = false
    backgroundColor = .clear
    hasShadow = true
    hidesOnDeactivate = false
    collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .transient]
  }
  func place(_ size: NSSize, at p: NSPoint, gap: CGFloat = 12) {
    let frame = (NSScreen.screens.first { $0.frame.contains(p) } ?? NSScreen.main)!.visibleFrame
      .insetBy(dx: 8, dy: 8)
    let y = p.y - size.height - gap
    setFrame(
      NSRect(
        x: max(frame.minX, min(frame.maxX - size.width, p.x - 22)),
        y: max(frame.minY, min(frame.maxY - size.height, y < frame.minY ? p.y + gap : y)),
        width: size.width, height: size.height), display: true)
  }
}

struct Snapshot {
  let items: [NSPasteboardItem]
  let revision: Int
  init?(_ board: NSPasteboard) {
    let version = board.changeCount
    var copies = [NSPasteboardItem]()
    for item in board.pasteboardItems ?? [] {
      let copy = NSPasteboardItem()
      for type in item.types {
        guard let data = item.data(forType: type) else {
          if type.rawValue == "public.utf16-external-plain-text",
            item.string(forType: .string) != nil
          {
            continue
          }
          return nil
        }
        guard copy.setData(data, forType: type) else { return nil }
      }
      copies.append(copy)
    }
    guard board.changeCount == version else { return nil }
    items = copies
    revision = version
  }
  @discardableResult func restore(_ board: NSPasteboard, ifOwned version: Int) -> Bool {
    guard board.changeCount == version else { return false }
    board.clearContents()
    return items.isEmpty || board.writeObjects(items)
  }
}

/// Wait for a new clipboard generation. Never interpret the previous clipboard as a selection.
@MainActor
func captureCopy(on board: NSPasteboard, retry: ((Int) -> Bool)? = nil, send: () -> Bool) async
  -> Selection?
{
  guard let saved = Snapshot(board), board.changeCount == saved.revision else {
    if board.name == .general { CaptureLog.record(.snapshotUnavailable, board: board) }
    return nil
  }
  guard send() else { return nil }
  var copied: Int?
  defer {
    if board.name == .general { CaptureLog.record(.result, board: board) }
    if let copied { saved.restore(board, ifOwned: copied) }
  }
  // Give the page 400 ms per attempt. A changed board, even without text, rules out a retry.
  for attempt in 0...1 {
    if attempt == 1 {
      guard copied == nil, board.changeCount == saved.revision, let retry else { break }
      if !retry(saved.revision) && board.changeCount == saved.revision { break }
    }
    for _ in 0..<20 {
      try? await Task.sleep(nanoseconds: 20_000_000)
      let version = board.changeCount
      guard version != saved.revision else { continue }
      if let copied, copied != version { return nil }
      copied = version
      if let result = Selection(board.string(forType: .string), range: nil),
        board.changeCount == version
      {
        return result
      }
    }
  }
  return nil
}
