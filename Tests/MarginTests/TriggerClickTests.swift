import AppKit
import Testing

@testable import Margin

@MainActor @Test func inactiveTriggerReceivesFirstClickWithoutTakingFocus() throws {
  _ = NSApplication.shared
  let panel = Palette.trigger()
  var clicks = 0
  let host = TriggerHost(rootView: SelectionTrigger { clicks += 1 })
  panel.contentView = host
  panel.place(SelectionTrigger.panelSize, at: NSPoint(x: 250, y: 310))
  panel.orderFrontRegardless()
  defer { panel.orderOut(nil) }
  host.layoutSubtreeIfNeeded()
  let center = NSPoint(x: 28, y: 28)
  let hit = try #require(host.hitTest(center))
  #expect(hit === host)
  #expect(hit.acceptsFirstMouse(for: nil))
  #expect(!panel.canBecomeKey)
  for type: NSEvent.EventType in [.leftMouseDown, .leftMouseUp] {
    let event = try #require(
      NSEvent.mouseEvent(
        with: type, location: center, modifierFlags: [],
        timestamp: ProcessInfo.processInfo.systemUptime,
        windowNumber: panel.windowNumber, context: nil, eventNumber: 1, clickCount: 1, pressure: 1))
    panel.sendEvent(event)
  }
  #expect(clicks == 1)
  #expect(!panel.isKeyWindow)
}
