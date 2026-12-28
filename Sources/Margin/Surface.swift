import SwiftUI

enum Page {
  case welcome, key, choose, waiting, preview, settings, denied, failure, copy, copied, unchanged,
    empty
}
struct Mark: Shape {
  func path(in r: CGRect) -> Path {
    var p = Path()
    for (x, y) in [(0.95, 0.2), (0.60, 0.5), (0.82, 0.8)] {
      p.move(to: CGPoint(x: 0.06 * r.width, y: y * r.height))
      p.addLine(to: CGPoint(x: x * r.width, y: y * r.height))
    }
    p.move(to: CGPoint(x: r.width * 0.75, y: r.height * 0.49))
    p.addLine(to: CGPoint(x: r.width * 0.95, y: r.height * 0.31))
    return p
  }
}
struct Surface: View {
  @ObservedObject var m: Controller
  @Environment(\.colorScheme) var scheme
  @FocusState var writing: Bool
  var clean: Bool { m.clean }
  var green: Color {
    scheme == .dark
      ? Color(red: 0.42, green: 0.89, blue: 0.76) : Color(red: 0.02, green: 0.38, blue: 0.32)
  }
  var title: String {
    switch m.page {
    case .choose: return "Rewrite"
    case .preview, .waiting: return Edit.names[m.preset]
    case .welcome: return "Welcome to Margin"
    case .key: return "Connect " + m.provider
    case .settings: return "Margin"
    case .denied: return "Allow selection access"
    case .failure:
      return m.problem == .offline
        ? "Offline" : m.problem == .key ? "Key rejected" : "Original unchanged"
    case .copy: return Edit.names[m.preset]
    case .copied: return "Copied"
    case .unchanged: return "No changes needed"
    case .empty: return "No selection found"
    }
  }
  var body: some View {
    VStack(alignment: .leading, spacing: 14) {
      HStack(spacing: 9) {
        Mark().stroke(green, style: StrokeStyle(lineWidth: 2.4, lineCap: .round)).frame(
          width: 19, height: 19)
        Text(title).font(.system(size: 15, weight: .semibold))
        Spacer()
        if m.page == .choose {
          Text("\(m.input.count) characters").foregroundStyle(.secondary).font(.caption)
        }
        if m.page == .preview || m.page == .copy {
          let delta = m.output.count - m.input.count
          if delta != 0 {
            Text(String(format: "%+d", delta) + (abs(delta) == 1 ? " char" : " chars")).font(
              .caption
            ).foregroundStyle(.secondary)
          }
        }
        if m.mock && [.settings, .welcome, .key].contains(m.page) {
          Text("OFFLINE DEMO").font(.system(size: 10, weight: .semibold)).foregroundStyle(green)
        }
        Button(action: m.close) {
          Image(systemName: "xmark.circle.fill").font(.system(size: 16)).frame(
            width: 23, height: 23
          ).contentShape(Rectangle()).foregroundStyle(.secondary)
        }
        .buttonStyle(.plain).help("Close (Esc)").accessibilityLabel("Close")
      }
      if m.page != .copied { Divider() }
      contents
    }
    .padding(18).frame(width: 372, alignment: .leading)
    .background(Color(nsColor: .windowBackgroundColor), in: RoundedRectangle(cornerRadius: 17))
    .overlay(RoundedRectangle(cornerRadius: 17).strokeBorder(Color.primary.opacity(0.14)))
    .tint(green)
    .onChange(of: m.page) { _, _ in writing = false }
    .onReceive(NotificationCenter.default.publisher(for: .init("MarginWrite"))) { _ in
      writing = true
    }
    .onChange(of: writing) { _, v in m.typing = v }
  }
  @ViewBuilder var contents: some View {
    switch m.page {
    case .choose:
      if m.focus == nil {
        Label(String(m.input.prefix(100)), systemImage: "doc.on.clipboard").font(.callout)
          .lineLimit(1).foregroundStyle(.secondary)
      }
      VStack(spacing: 2) {
        ForEach(0..<4, id: \.self) { i in
          OptionRow(i: i, green: green, direct: m.editable) { m.start(i) }
        }
      }
      HStack {
        Image(systemName: "pencil").foregroundStyle(green)
        TextField("Tab to add an instruction…", text: $m.instruction)
          .textFieldStyle(.plain).focused($writing).onSubmit { m.start(4) }.accessibilityLabel(
            "Custom instruction")
        Button(action: { m.start(4) }) { Image(systemName: "return") }
          .buttonStyle(.plain).disabled(m.instruction.trimmingCharacters(in: .whitespaces).isEmpty)
          .accessibilityLabel("Run instruction")
      }.padding(10).background(.primary.opacity(0.055), in: RoundedRectangle(cornerRadius: 9))
    case .waiting:
      HStack {
        ProgressView().controlSize(.small)
        Text(m.mock ? "Editing offline…" : "Editing with " + m.provider + "…")
        Spacer()
        Button("Cancel", action: m.close)
      }
    case .copied:
      EmptyView()
    case .preview, .copy:
      if m.page == .copy {
        Label(
          m.copyFailed ? "Couldn’t copy. Try again." : "Copy the result to use it elsewhere.",
          systemImage: "doc.on.doc"
        )
        .font(.callout).foregroundStyle(.secondary)
      }
      if m.input.count > 1200 {
        Text(clean ? "Edited text   ·   Space to compare" : "Changes   ·   Space to read")
          .font(.caption).foregroundStyle(green)
      }
      ScrollView {
        (clean ? [Span(text: m.output, kind: 0)] : m.spans).reduce(Text("")) { text, span in
          let space = span.kind != 0 && span.text.hasSuffix(" ")
          let t = Text(verbatim: space ? String(span.text.dropLast()) : span.text)
          if span.kind < 0 {
            return text + t.foregroundColor(.secondary).strikethrough() + Text(" ")
          }
          if span.kind > 0 {
            return text + t.foregroundColor(green).underline() + Text(space ? " " : "")
          }
          return text + t
        }.font(.system(size: 15)).lineSpacing(5).frame(maxWidth: .infinity, alignment: .leading)
          .accessibilityLabel(m.output)
      }.frame(maxHeight: 211).fixedSize(horizontal: false, vertical: true)
      Divider()
      HStack {
        Button("Tab   Change") { m.show(.choose) }.buttonStyle(.plain)
        Spacer()
        Button(action: m.toggleReading) {
          Image(systemName: clean ? "eye.slash" : "eye").frame(width: 28, height: 26).contentShape(
            Rectangle())
        }.buttonStyle(.plain).help(clean ? "Show changes (Space)" : "Read clean text (Space)")
          .accessibilityLabel(clean ? "Show changes" : "Read clean text")
        if m.page == .preview {
          Button("Copy  ⌘C", action: m.copyResult).controlSize(.large).accessibilityLabel(
            "Copy result")
        }
        primary(m.page == .copy ? "Copy  ↵" : "Replace  ↵", m.apply)
      }
    case .welcome:
      Text(
        "Select text, then right-click and choose Services → Rewrite with Margin"
          + (Shortcut.bindings[m.shortcut].key == nil
            ? "." : " or press " + Shortcut.choices[m.shortcut] + ".")
      ).lineSpacing(3)
      Text("Press 1 for instant fixes in editors. On read-only text, review and copy your edit.")
        .foregroundStyle(.secondary)
      HStack {
        Button("Settings") { m.settings() }
        Spacer()
        primary("Set up API key", m.setup)
      }
    case .key:
      Text(
        m.mock
          ? "Demo mode uses sample edits. Enter a dummy key to try setup. Nothing is stored."
          : "Margin stores your key in macOS Keychain. Selected text and instructions go to "
            + m.provider + " only when you run an edit."
      ).lineSpacing(3)
      SecureField(m.provider + " API key", text: $m.draft).onSubmit(m.save)
      if !m.notice.isEmpty { Text(m.notice).foregroundStyle(.orange) }
      HStack {
        Button("Settings", action: m.settings)
        Spacer()
        primary(m.mock ? "Try setup" : "Save to Keychain", m.save).disabled(m.draft.isEmpty)
      }
    case .settings:
      Grid(alignment: .leading, horizontalSpacing: 14, verticalSpacing: 10) {
        GridRow {
          Text("Provider")
          Picker("Provider", selection: $m.router) {
            Text("Anthropic").tag(false)
            Text("OpenRouter").tag(true)
          }
          .labelsHidden()
        }
        GridRow {
          Text("Model")
          Picker("Model", selection: $m.model) {
            ForEach(Edit.models, id: \.self) { Text($0).tag($0) }
          }
          .labelsHidden()
        }
        GridRow {
          Text("Shortcut")
          Picker("Shortcut", selection: $m.shortcut) {
            ForEach(Shortcut.choices.indices, id: \.self) { Text(Shortcut.choices[$0]).tag($0) }
          }.labelsHidden()
        }
      }
      HStack {
        Button("Set API key…", action: m.setup)
        Spacer()
        Text(m.notice).font(.caption).foregroundStyle(.secondary)
      }
      Divider()
      Toggle(isOn: $m.floating) {
        Text("Show button after selection").frame(maxWidth: .infinity, alignment: .leading)
      }.toggleStyle(.switch).controlSize(.small)
      if m.floating {
        HStack {
          Text("Skip bundle IDs containing these terms")
          Spacer()
          Button("Reset") { m.block = Guardrail.excluded }.buttonStyle(.plain).foregroundStyle(
            green)
        }.font(.caption)
        TextField("Comma-separated bundle IDs", text: $m.block, axis: .vertical).lineLimit(3...3)
          .font(.system(size: 12))
      }
      if !m.trusted { Button("How to enable Accessibility…") { m.show(.denied) } }
      Divider()
      HStack {
        Button("Quit Margin", action: m.quit)
        Spacer()
        primary("Edit clipboard", m.clipboard)
      }
    case .denied:
      Text(
        "Accessibility lets Margin read the selection and paste your edit with the shortcut or selection button."
      ).lineSpacing(3)
      Text("Without access, use Services → Rewrite with Margin or edit a copy from the clipboard.")
        .foregroundStyle(.secondary)
      HStack {
        Button("Edit clipboard", action: m.clipboard)
        Spacer()
        primary("Open Accessibility", m.access)
      }
    case .failure, .empty, .unchanged:
      Text(
        m.page == .failure
          ? m.problem.rawValue
          : m.page == .empty
            ? "Highlight a passage in the editor, or choose Edit clipboard."
            : "The original text is intact.")
      HStack {
        Button("Settings", action: m.settings)
        Spacer()
        if m.page == .empty {
          primary("Edit clipboard", m.clipboard)
        } else if m.page == .unchanged {
          primary("Done", m.close)
        } else if m.problem == .key {
          primary("Update key", m.setup)
        } else if !m.input.isEmpty && m.problem != .large {
          primary("Try again") { m.start(m.preset) }
        } else {
          primary("Close", m.close)
        }
      }
    }
  }
  func primary(_ label: String, _ action: @escaping () -> Void) -> some View {
    Button(label, action: action).buttonStyle(.borderedProminent).controlSize(.large)
  }
}
struct OptionRow: View {
  let i: Int, green: Color, direct: Bool, action: () -> Void
  @State var hover = false
  var body: some View {
    Button(action: action) {
      HStack(spacing: 11) {
        Text("\(i+1)").font(.system(size: 12, weight: .semibold, design: .rounded)).frame(
          width: 23, height: 22
        )
        .background(green.opacity(0.11), in: RoundedRectangle(cornerRadius: 6)).foregroundStyle(
          green)
        Text(Edit.names[i]).font(.system(size: 14, weight: .medium))
        Spacer()
        Text([direct ? "Replace now" : "Review", "Team", "Warm", "−40%"][i]).font(.caption)
          .foregroundStyle(.secondary)
      }.padding(7).background(
        green.opacity(hover ? 0.09 : 0), in: RoundedRectangle(cornerRadius: 8)
      ).contentShape(Rectangle())
    }.buttonStyle(.plain).onHover { hover = $0 }
  }
}
