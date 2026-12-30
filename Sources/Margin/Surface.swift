import ServiceManagement
import SwiftUI

enum Page {
  case packs, welcome, key, choose, waiting, preview, settings, denied, failure, copy, copied,
    unchanged,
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
    case .preview, .waiting: return m.resultTitle
    case .packs: return "Set up voice on this Mac"
    case .welcome: return "Welcome to Margin"
    case .key: return "Connect " + m.provider.rawValue
    case .settings: return "Margin"
    case .denied: return "Allow selection access"
    case .failure:
      return m.problem == .offline
        ? "Offline" : m.problem == .key ? "Key rejected" : "Original unchanged"
    case .copy: return m.resultTitle
    case .copied: return "Copied"
    case .unchanged: return "No changes needed"
    case .empty: return "Speak → English"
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
        if (m.page == .preview || m.page == .copy) && m.languageTask == .edit {
          let delta = m.output.count - m.input.count
          if delta != 0 {
            Text(String(format: "%+d", delta) + (abs(delta) == 1 ? " char" : " chars")).font(
              .caption
            ).foregroundStyle(.secondary)
          }
        }
        if m.mock && !(m.proof && args.contains("--docs"))
          && [.settings, .welcome, .key].contains(m.page)
        {
          Text("OFFLINE DEMO").font(.system(size: 10, weight: .semibold)).foregroundStyle(green)
        }
        Button(action: m.page == .packs ? m.finishPackSetup : m.close) {
          Image(systemName: "xmark.circle.fill").font(.system(size: 16)).frame(
            width: 23, height: 23
          ).contentShape(Rectangle()).foregroundStyle(.secondary)
        }
        .buttonStyle(.plain).help("Close (Esc)").accessibilityLabel("Close")
      }
      if m.page != .copied { Divider() }
      if !m.acceptingVoice && !m.transcript.isEmpty {
        Label(m.transcript, systemImage: "waveform").foregroundStyle(green).lineLimit(3)
      }
      contents
    }
    .padding(18).frame(width: [.packs, .welcome].contains(m.page) ? 436 : 372, alignment: .leading)
    .background(Color(nsColor: .windowBackgroundColor), in: RoundedRectangle(cornerRadius: 17))
    .overlay(RoundedRectangle(cornerRadius: 17).strokeBorder(Color.primary.opacity(0.14)))
    .tint(green)
    .onChange(of: m.page) { _, _ in writing = false }
    .onReceive(NotificationCenter.default.publisher(for: .init("MarginWrite"))) { _ in
      writing = true
    }
    .onChange(of: writing) { _, v in m.typing = v }
  }
  @ViewBuilder var packProgress: some View {
    if let file = m.packs.current {
      VStack(alignment: .leading, spacing: 6) {
        HStack {
          Text(file.title).fontWeight(.medium)
          Spacer()
          Text(m.packs.fraction, format: .percent.precision(.fractionLength(0)))
            .monospacedDigit().foregroundStyle(.secondary)
          if m.page != .packs { Button("Cancel", action: m.stopDownloads).controlSize(.small) }
        }
        ProgressView(value: m.packs.fraction).accessibilityLabel("Downloading " + file.title)
      }
    }
    if !m.packs.message.isEmpty {
      Text(m.packs.message).font(.callout).fixedSize(horizontal: false, vertical: true)
    }
  }
  @ViewBuilder var languagePacks: some View {
    VStack(alignment: .leading, spacing: 9) {
      ForEach(VoiceLanguage.supported, id: \.self) { language in
        if let asset = language.asset {
          HStack {
            let installed = m.packs.installed.contains(asset)
            if m.page == .packs {
              Toggle(
                language.name,
                isOn: Binding(
                  get: { m.packs.selected.contains(language) },
                  set: { m.selectPack(language, enabled: $0) }
                )
              ).toggleStyle(.checkbox).disabled(installed)
            } else {
              Text(language.name)
            }
            Spacer()
            Text(
              installed
                ? "Installed"
                : ByteCountFormatter.string(fromByteCount: asset.bytes, countStyle: .file)
            )
            .font(.callout).foregroundStyle(.secondary)
            if m.page == .settings {
              Button(installed ? "Remove" : "Add") { m.manage(asset) }
                .controlSize(.small).disabled(m.packs.current != nil)
                .accessibilityLabel((installed ? "Remove " : "Add ") + language.name)
            }
          }
        }
      }
    }.padding(12).background(green.opacity(0.08), in: RoundedRectangle(cornerRadius: 9))
    packProgress
  }
  @ViewBuilder var voiceRow: some View {
    if m.packs.current != nil {
      packProgress
    } else {
      HStack(spacing: 8) {
        switch m.voicePhase {
        case .idle:
          Button {
            writing = false
            m.beginVoice(click: true)
          } label: {
            Label("Click or hold Space", systemImage: "mic.fill")
              .fontWeight(.medium).foregroundStyle(green)
              .frame(maxWidth: .infinity, minHeight: 32, alignment: .leading)
              .contentShape(Rectangle())
          }.buttonStyle(.plain).help("Click once to finish on a pause, or hold Space to talk.")
        case .permission: Text("Waiting for microphone access…")
        case .starting:
          Button("Starting microphone… Cancel", action: m.releaseVoice).buttonStyle(.plain)
        case .listening:
          Button(action: m.releaseVoice) {
            Label(
              m.handsFree ? "Listening… Click to finish" : "Listening… Release to run",
              systemImage: "stop.circle.fill"
            ).foregroundStyle(green)
          }.buttonStyle(.plain)
        case .processing: Label("Transcribing on this Mac…", systemImage: "waveform")
        case .heard:
          Label(m.transcript, systemImage: "waveform").lineLimit(4)
            .fixedSize(horizontal: false, vertical: true)
        }
        Spacer(minLength: 0)
        if m.voicePhase == .idle {
          Picker("Voice language", selection: $m.voiceLanguage) {
            ForEach(VoiceLanguage.allCases, id: \.self) { Text($0.name).tag($0) }
          }.labelsHidden().frame(width: 103).accessibilityLabel("Voice language").help(
            "Auto detects English, Hindi and Gujarati.")
        } else {
          Text("Esc").font(.caption).foregroundStyle(.secondary)
        }
      }.padding(.horizontal, 10).frame(minHeight: 36).padding(.vertical, 2)
        .background(green.opacity(0.09), in: RoundedRectangle(cornerRadius: 9))
    }
    if !m.voiceMessage.isEmpty {
      Text(m.voiceMessage).font(.callout).fixedSize(horizontal: false, vertical: true)
    }
  }
  @ViewBuilder var contents: some View {
    switch m.page {
    case .choose:
      if m.focus == nil {
        Label(String(m.input.prefix(100)), systemImage: "doc.on.clipboard").font(.callout)
          .lineLimit(1).foregroundStyle(.secondary)
      }
      voiceRow
      VStack(spacing: 2) {
        ForEach(0..<4, id: \.self) { i in
          OptionRow(i: i, green: green, direct: m.editable) { m.start(i) }
        }
      }
      .disabled(m.voicePhase != .idle)
      HStack {
        Image(systemName: "pencil").foregroundStyle(green)
        TextField("Tab to add an instruction…", text: $m.instruction)
          .textFieldStyle(.plain).focused($writing).onSubmit { m.start(4) }.accessibilityLabel(
            "Custom instruction")
        Button(action: { m.start(4) }) { Image(systemName: "return") }
          .buttonStyle(.plain).disabled(m.instruction.trimmingCharacters(in: .whitespaces).isEmpty)
          .accessibilityLabel("Run instruction")
      }.padding(10).background(.primary.opacity(0.055), in: RoundedRectangle(cornerRadius: 9))
        .disabled(m.voicePhase != .idle)
    case .waiting:
      HStack {
        ProgressView().controlSize(.small)
        Text(m.mock ? "Editing offline…" : "Editing with " + m.provider.rawValue + "…")
        Spacer()
        Button("Cancel", action: m.close)
      }
    case .copied:
      EmptyView()
    case .preview, .copy:
      if m.page == .copy && (m.languageTask == .edit || m.copyFailed) {
        Label(
          m.copyFailed ? "Couldn’t copy. Try again." : "Copy the result to use it elsewhere.",
          systemImage: "doc.on.doc"
        )
        .font(.callout).foregroundStyle(.secondary)
      }
      if m.languageTask == .edit && m.input.count > 1200 {
        Text(clean ? "Edited text   ·   Space to compare" : "Changes   ·   Space to read")
          .font(.caption).foregroundStyle(green)
      }
      ScrollView {
        if m.languageTask != .edit {
          Text(verbatim: m.output).textSelection(.enabled).font(.system(size: 16))
            .lineSpacing(4).frame(maxWidth: .infinity, alignment: .leading)
        } else {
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
        }
      }.frame(maxHeight: 211).fixedSize(horizontal: false, vertical: true)
      Divider()
      HStack {
        Button(m.speechTranslation ? "Speak again" : "Tab   Change") { m.changeRequest() }
          .buttonStyle(.plain)
        Spacer()
        if m.languageTask == .edit {
          Button(action: m.toggleReading) {
            Image(systemName: clean ? "eye.slash" : "eye").frame(width: 28, height: 26)
              .contentShape(
                Rectangle())
          }.buttonStyle(.plain).help(clean ? "Show changes (Space)" : "Read clean text (Space)")
            .accessibilityLabel(clean ? "Show changes" : "Read clean text")
        }
        if m.page == .preview {
          Button("Copy  ⌘C", action: m.copyResult).controlSize(.large).accessibilityLabel(
            "Copy result")
        }
        primary(m.page == .copy ? "Copy  ↵" : "Replace  ↵", m.apply)
      }
    case .welcome:
      onboarding
    case .key:
      Text(
        m.mock
          ? "Demo mode uses sample edits. Enter a dummy key to try setup. Nothing is stored."
          : "Margin stores your key in macOS Keychain. Selected text and instructions go to "
            + m.provider.rawValue + " only when you run an edit."
      ).lineSpacing(3)
      SecureField(m.provider.rawValue + " API key", text: $m.draft).onSubmit(m.save)
      if !m.notice.isEmpty { Text(m.notice).foregroundStyle(.orange) }
      HStack {
        Button("Settings", action: m.settings)
        Spacer()
        primary(m.mock ? "Try setup" : "Save to Keychain", m.save).disabled(m.draft.isEmpty)
      }
    case .packs:
      Text(
        "Margin is downloading voice files for offline recognition. Your microphone stays off during setup."
      )
      .fixedSize(horizontal: false, vertical: true)
      languagePacks
      Text(
        "Includes speech and language detection for Auto. You can change languages anytime in Settings."
      )
      .font(.callout).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
      HStack {
        Button("Skip", action: m.finishPackSetup)
        Spacer()
        if !m.packs.message.isEmpty {
          primary("Retry") { m.download(m.packs.setupFiles) }
        } else if m.packs.selected.isEmpty {
          primary("Continue", m.finishPackSetup)
        } else {
          Text(m.packs.size + " total").foregroundStyle(.secondary)
        }
      }
    case .settings:
      providerPicker
      Grid(alignment: .leading, horizontalSpacing: 14, verticalSpacing: 10) {
        GridRow {
          Text("Model")
          if m.provider == .deepSeek {
            TextField(Provider.defaultDeepSeekModel, text: $m.deepSeekModel)
              .textFieldStyle(.roundedBorder).accessibilityLabel("DeepSeek model")
          } else {
            Picker("Model", selection: $m.model) {
              ForEach(Edit.models, id: \.self) { Text($0).tag($0) }
            }.labelsHidden()
          }
        }
        GridRow {
          Text("Microphone")
          Picker("Microphone", selection: $m.preferBuiltIn) {
            Text("Built-in if available").tag(true)
            Text("System default").tag(false)
          }.labelsHidden()
        }
        GridRow {
          Text("Shortcut")
          Picker("Shortcut", selection: $m.shortcut) {
            ForEach(Shortcut.choices.indices, id: \.self) { Text(Shortcut.choices[$0]).tag($0) }
          }.labelsHidden()
        }
      }
      HStack {
        Button("Setup guide…", action: m.openGuide)
        Button("Set API key…", action: m.setup)
        Spacer()
        Text(m.notice).font(.caption).foregroundStyle(.secondary)
      }
      Divider()
      Text("Language packs").fontWeight(.semibold)
      languagePacks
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
        Button("Quit", action: m.quit)
        Button("Speak → English", action: m.speakEnglish)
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
    case .empty:
      voiceRow
      Text(
        "Speak a phrase to translate it into English. To rewrite selected text, highlight it first."
      )
      .font(.callout).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
      HStack {
        Button("Settings", action: m.settings)
        Spacer()
        primary("Edit clipboard", m.clipboard)
      }.disabled(m.voicePhase != .idle)
    case .failure, .unchanged:
      Text(
        m.page == .failure
          ? m.problem.rawValue
          : "The original text is intact.")
      HStack {
        Button("Settings", action: m.settings)
        Spacer()
        if m.page == .unchanged {
          primary("Done", m.close)
        } else if m.problem == .key {
          primary("Update key", m.setup)
        } else if !m.input.isEmpty && m.problem != .large {
          if m.problem == .noAnswer {
            primary("Change instruction", m.changeRequest)
          } else {
            primary("Try again") { m.start(m.preset) }
          }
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

extension Surface {
  func step(_ number: Int, _ name: String, _ complete: Bool) -> some View {
    HStack(spacing: 9) {
      Image(systemName: complete ? "checkmark.circle.fill" : "\(number).circle")
        .font(.system(size: 18)).foregroundStyle(complete ? .green : green)
        .accessibilityLabel(complete ? "Step \(number) complete" : "Step \(number)")
      Text(name).font(.headline)
    }
  }

  var providerPicker: some View {
    Picker("Provider", selection: $m.provider) {
      ForEach(Provider.allCases, id: \.self) { Text($0.rawValue).tag($0) }
    }.pickerStyle(.segmented).labelsHidden()
  }

  var onboarding: some View {
    VStack(alignment: .leading, spacing: 12) {
      step(1, "Install in Applications", m.guide.installed)
      if !m.guide.installed {
        Button("Move to Applications", action: m.moveToApplications).padding(.leading, 27)
      }
      Divider()
      step(
        2, m.guide.skipped && !m.guide.allowed ? "Accessibility skipped" : "Allow Accessibility",
        m.guide.allowed)
      if !m.guide.allowed {
        VStack(alignment: .leading, spacing: 7) {
          Text(
            Shortcut.bindings[m.shortcut].key == nil
              ? "Edit selected text in place."
              : "Use " + Shortcut.choices[m.shortcut] + " to edit selected text in place."
          ).foregroundStyle(.secondary)
          Button("Allow Accessibility", action: m.allowAccess)
          if !m.guide.skipped {
            Button("Skip (Right-click Services still works)") { m.guide.skipped = true }
              .buttonStyle(.plain).font(.callout).foregroundStyle(.secondary)
          }
        }.padding(.leading, 27).disabled(!m.guide.installed)
      }
      Divider()
      step(3, "Connect and try Fix Grammar", m.guide.tested)
      VStack(alignment: .leading, spacing: 9) {
        providerPicker
        SecureField(
          m.guide.saved ? "Saved in Keychain • enter to replace" : m.provider.rawValue + " API key",
          text: Binding(
            get: { m.draft },
            set: {
              m.draft = $0
              m.guide.tested = false
            })
        ).id(m.provider)
        Text(
          m.mock
            ? "Use a dummy key. This demo stays on your Mac."
            : "Testing sends this sentence to " + m.provider.rawValue
              + " and saves a working key in Keychain."
        )
        .font(.callout).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
        TextField("Sentence to fix", text: $m.guide.sentence)
        HStack {
          Button(
            m.guide.busy && m.guide.installed ? "Testing…" : "Test Fix Grammar",
            action: m.testGrammar
          )
          .disabled((!m.guide.saved && m.draft.isEmpty) || m.guide.sentence.isEmpty)
          if m.guide.tested { Text("Test passed").foregroundStyle(green) }
        }
      }.textFieldStyle(.roundedBorder).padding(.leading, 27).disabled(!m.guide.installed)
      if !m.guide.message.isEmpty {
        Text(m.guide.message).foregroundStyle(.orange).fixedSize(horizontal: false, vertical: true)
      }
      Divider()
      HStack {
        if m.guide.approval {
          Button("Approve in Login Items") { SMAppService.openSystemSettingsLoginItems() }
        } else {
          Toggle("Launch at login", isOn: Binding(get: { m.guide.login }, set: m.setLogin))
            .disabled(!m.guide.installed)
        }
        Spacer()
        primary("Done — run in menu bar", m.finishGuide).disabled(!m.guide.ready)
      }
    }
    .disabled(m.guide.busy)
    .task {
      while !Task.isCancelled {
        do { try await Task.sleep(for: .milliseconds(800)) } catch { return }
        m.refreshGuide()
      }
    }
    .onChange(of: m.guide) { _, _ in m.resize() }
  }
}
