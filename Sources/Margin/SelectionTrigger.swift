import SwiftUI

struct SelectionTrigger: View {
  // Leave room for the shadow inside the transparent, borderless panel.
  static let panelSize = NSSize(width: 56, height: 56)
  static let ink = Color(.sRGB, red: 24 / 255, green: 24 / 255, blue: 27 / 255, opacity: 1)
  @Environment(\.colorScheme) private var scheme
  @Environment(\.accessibilityReduceMotion) private var reduceMotion
  @State private var hovering = false
  let action: () -> Void

  var body: some View {
    let dark = scheme == .dark
    let foreground: Color = dark ? Self.ink : .white
    ZStack {
      Circle()
        .fill(dark ? Color.white : Self.ink)
        .overlay(Circle().fill(foreground.opacity(hovering ? 0.09 : 0)))
        .overlay(Circle().strokeBorder(foreground.opacity(0.20), lineWidth: 0.5))
        .shadow(color: .black.opacity(0.16), radius: 8, x: 0, y: 2)
        .overlay {
          Image(systemName: "pencil.line")
            .font(.system(size: 16, weight: .semibold))
            .symbolRenderingMode(.monochrome)
            .foregroundStyle(foreground)
        }
        .frame(width: 30, height: 30)
        .contentShape(Circle())
    }
    .accessibilityElement(children: .ignore)
    .accessibilityAddTraits(.isButton)
    .accessibilityAction { action() }
    .accessibilityLabel("Rewrite selection")
    .help("Rewrite selection")
    .offset(y: hovering && !reduceMotion ? -1 : 0)
    .onHover { hovering = $0 }
    .animation(reduceMotion ? nil : .easeOut(duration: 0.13), value: hovering)
    .frame(width: Self.panelSize.width, height: Self.panelSize.height)
  }
}

final class TriggerHost: NSHostingView<SelectionTrigger> {
  // Keep the SwiftUI drawing and accessibility action, but route pointer clicks through
  // AppKit. The source must still own keyboard focus when chipClick validates its selection.
  private var pressed = false
  override func hitTest(_ point: NSPoint) -> NSView? {
    bounds.contains(convert(point, from: superview)) ? self : nil
  }
  override var acceptsFirstResponder: Bool { false }
  override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
  override func mouseDown(with event: NSEvent) {
    pressed = true
  }
  override func mouseUp(with event: NSEvent) {
    defer { pressed = false }
    guard pressed, bounds.contains(convert(event.locationInWindow, from: nil)) else { return }
    rootView.action()
  }
}
