import Carbon
import SwiftUI

var args: [String] { CommandLine.arguments }
let app = NSApplication.shared
let delegate = Controller()
app.delegate = delegate
app.run()

class Controller: NSObject, NSApplicationDelegate, ObservableObject {
  let mock = args.contains("--mock-api")
  var proof: Bool { mock && args.contains("--verify") }
  let prefs = UserDefaults.standard
  var trusted: Bool { (!proof || args.contains("--voice-host")) && AXIsProcessTrusted() }
  @Published var provider: Provider = .anthropic {
    didSet {
      remember(provider.rawValue, "provider")
      draft = ""
      notice = ""
      if page == .welcome && presented {
        guide.saved = key != nil
        guide.tested = false
        guide.message = ""
      }
    }
  }
  @Published var deepSeekModel = Provider.defaultDeepSeekModel {
    didSet { remember(deepSeekModel, "deepSeekModel") }
  }
  var selectedModel: String { provider.model(provider == .deepSeek ? deepSeekModel : model) }
  @Published var model = Edit.models[0] { didSet { remember(model, "model") } }
  @Published var shortcut = Shortcut.defaultIndex {
    didSet {
      remember(shortcut, "shortcut")
      bind()
    }
  }
  @Published var floating = false {
    didSet {
      remember(floating, "floating")
      watch()
      resize()
    }
  }
  @Published var block = Guardrail.excluded { didSet { remember(block, "block") } }
  @Published var guide = Onboarding()
  var guideTask: Task<Void, Never>?
  @Published var page = Page.welcome
  @Published var clean = false
  @Published var voiceLanguage: VoiceLanguage = .auto {
    didSet {
      detectedPack = nil
      voiceMessage = ""
      remember(voiceLanguage.rawValue, "voiceLanguage")
    }
  }
  @Published var preferBuiltIn = true {
    didSet { remember(preferBuiltIn, "preferBuiltIn") }
  }
  var store = ModelStore()
  @Published var packs = PackPlan()
  var packTask: Task<Void, Never>?
  var detectedPack: VoiceLanguage?
  @Published var handsFree = false
  var acceptingVoice: Bool { page == .choose || page == .empty }
  var speechTranslation = false
  var languageTask = LanguageTask.edit
  var resultTitle: String { preset == 4 ? languageTask.title : Edit.names[preset] }
  @Published var voicePhase = VoicePhase.idle
  @Published var voiceMessage = ""
  @Published var transcript = ""
  var voice: VoiceCapture?
  var voiceTimer: Timer?
  @Published var instruction = ""
  @Published var draft = ""
  @Published var notice = ""
  var presented = false
  var typing = false
  var problem = Problem.empty
  var input = "", output = ""
  var spans = [Span]()
  var preset = 0
  var anchor = NSPoint.zero
  var focus: Focus?
  var editable: Bool { focus?.editable == true }
  lazy var proofBoard = NSPasteboard.withUniqueName()
  var proofReplacement: String?
  var copyFailed = false
  var work: Task<Void, Never>?
  var serial = 0
  var transferring = false
  var clipboardSnapshot: (Snapshot, Int)?
  lazy var panel = Palette()
  lazy var chip = Palette.trigger()
  lazy var hotkey = Shortcut { [weak self] in self?.trigger() }
  lazy var status = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
  var monitor: Any?, local: Any?, outside: Any?
  var timer: Timer?
  var chipFocus: Focus?
  var demoKeys = Set<Provider>()
  var key: String? { mock ? (demoKeys.contains(provider) ? "demo" : nil) : Vault.read(provider) }
  var sample: String { "I just wanted to check if we can send teh files to @Mira today." }
  func remember(_ value: Any, _ name: String) { if !mock { prefs.set(value, forKey: name) } }
  func applicationDidFinishLaunching(_ n: Notification) {
    NSApp.setActivationPolicy(.accessory)
    NSApp.servicesProvider = self
    if !proof { CaptureLog.record(.launch) }
    let icon = NSImage(size: NSSize(width: 18, height: 18), flipped: true) { r in
      let p = NSBezierPath()
      for (x, y) in [(16, 4), (10, 9), (14, 14)] {
        p.move(to: NSPoint(x: 2, y: y))
        p.line(to: NSPoint(x: x, y: y))
      }
      p.move(to: NSPoint(x: 13, y: 9))
      p.line(to: NSPoint(x: 16, y: 6))
      p.lineWidth = 2.2
      p.lineCapStyle = .round
      NSColor.black.setStroke()
      p.stroke()
      return true
    }
    icon.isTemplate = true
    status.button?.image = icon
    status.button?.toolTip = "Margin settings"
    status.button?.setAccessibilityLabel("Margin settings")
    status.button?.target = self
    status.button?.action = #selector(toggle)
    if !mock {
      provider = Provider.restored(
        prefs.string(forKey: "provider"), legacyRouter: prefs.bool(forKey: "router"))
      deepSeekModel = prefs.string(forKey: "deepSeekModel") ?? Provider.defaultDeepSeekModel
      preferBuiltIn = prefs.object(forKey: "preferBuiltIn") as? Bool ?? true
      voiceLanguage = VoiceLanguage(rawValue: prefs.string(forKey: "voiceLanguage") ?? "") ?? .auto
      model = prefs.string(forKey: "model") ?? model
      block = prefs.string(forKey: "block") ?? block
      floating = prefs.bool(forKey: "floating")
      shortcut = Shortcut.restoredIndex(
        prefs.object(forKey: "shortcut") as? Int,
        legacy: prefs.integer(forKey: "shortcutVersion") < 2)
      prefs.set(2, forKey: "shortcutVersion")
    } else {
      bind()
    }
    NotificationCenter.default.addObserver(
      self, selector: #selector(lostPanelFocus),
      name: NSWindow.didResignKeyNotification, object: panel)
    local = NSEvent.addLocalMonitorForEvents(matching: [.keyDown, .keyUp]) { [weak self] event in
      self?.handle(event) == true ? nil : event
    }
    outside = NSEvent.addGlobalMonitorForEvents(matching: [.leftMouseDown, .rightMouseDown]) {
      [weak self] _ in
      guard self?.proof != true, self?.voicePhase != .permission, self?.isOverChip != true else {
        return
      }
      self?.hideChip()
      if self?.presented == true && self?.page != .welcome && self?.page != .packs { self?.close() }
    }
    anchor = NSEvent.mouseLocation
    if mock && args.contains("--idle-check") {
      print("idle", getpid())
      fflush(stdout)
      DispatchQueue.main.asyncAfter(deadline: .now() + 24) { self.quit() }
      return
    }
    if proof {
      verify()
      return
    }
    if !mock && !prefs.bool(forKey: "voiceSetupShown") {
      startPackSetup()
      remember(true, "voiceSetupShown")
      return
    }
    finishStartup()
  }
  func finishStartup() {
    if Onboarding.shouldOpen(
      completed: !mock && prefs.bool(forKey: "onboardingComplete"),
      hasKey: key != nil
        || (!mock && Provider.allCases.contains { $0 != provider && Vault.read($0) != nil }))
    {
      openGuide()
    } else if !notice.isEmpty {
      show(.settings)
    }
  }
  func bind() {
    if !Shortcut.choices.indices.contains(shortcut) {
      shortcut = Shortcut.defaultIndex
      return
    }
    notice = hotkey.bind(shortcut) ? "" : "Shortcut in use"
  }
  @objc func toggle() {
    guard !transferring else { return }
    if panel.isVisible {
      close()
      return
    }
    anchor = NSEvent.mouseLocation
    settings()
  }
  func settings() {
    notice = ""
    bind()
    draft = ""
    show(.settings)
  }
  func setup() {
    notice = ""
    draft = ""
    show(.key)
  }
  func save() {
    let value = draft.trimmingCharacters(in: .whitespacesAndNewlines)
    guard !value.isEmpty else {
      notice = "Enter a key."
      resize()
      return
    }
    guard mock || Vault.save(value, provider) else {
      notice = "Keychain unavailable."
      resize()
      return
    }
    if mock { demoKeys.insert(provider) }
    draft = ""
    notice = mock ? "Demo ready" : "Key saved"
    show(input.isEmpty ? .settings : .choose)
  }
  func access() {
    if !proof {
      NSWorkspace.shared.open(
        URL(
          string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Accessibility")!)
    }
    close()
  }
  func quit() {
    restore()
    NSApp.terminate(nil)
  }
  func applicationWillTerminate(_ notification: Notification) { restore() }
  func toggleReading() {
    clean.toggle()
    resize()
  }
  func resize() {
    DispatchQueue.main.async { [weak self] in
      guard let self, let v = self.panel.contentView else { return }
      self.panel.place(v.fittingSize, at: self.anchor)
    }
  }
  func show(_ next: Page) {
    if next != page {
      stopDownloads()
      detectedPack = nil
    }
    if next == .settings { packs = PackPlan(store) }
    if next == .choose || next == .empty || voicePhase != .idle { cancelVoice() }
    if next == .choose { speechTranslation = false }
    hideChip()
    typing = false
    clean = (next == .preview || next == .copy) && input.count > 1200
    if page == .welcome && next != .welcome { clearGuide() }
    panel.isMovableByWindowBackground = next == .welcome || next == .packs
    page = next
    let v = NSHostingView(rootView: Surface(m: self))
    v.sizingOptions = [.intrinsicContentSize]
    v.setFrameSize(v.fittingSize)
    panel.contentView = v
    panel.place(v.fittingSize, at: anchor)
    let animate =
      !panel.isVisible && !NSWorkspace.shared.accessibilityDisplayShouldReduceMotion && !proof
    panel.alphaValue = animate ? 0 : 1
    presented = true
    panel.makeKeyAndOrderFront(nil)
    panel.makeFirstResponder(nil)
    if animate {
      NSAnimationContext.runAnimationGroup {
        $0.duration = 0.115
        panel.animator().alphaValue = 1
      }
    }
    resize()
  }
  func clearGuide() {
    guideTask?.cancel()
    guideTask = nil
    draft = ""
    guide = Onboarding()
  }
  func close() {
    stopDownloads()
    detectedPack = nil
    if page == .welcome { clearGuide() }
    presented = false
    speechTranslation = false
    cancelVoice()
    serial += 1
    work?.cancel()
    panel.orderOut(nil)
    panel.contentView = nil
    input = ""
    output = ""
    draft = ""
    instruction = ""
    focus = nil
    spans = []
    notice = ""
  }
  func handle(_ event: NSEvent) -> Bool {
    guard panel.isVisible else { return false }
    if event.type == .keyUp {
      guard event.keyCode == 49, voicePhase != .idle else { return false }
      if !handsFree { releaseVoice() }
      return true
    }
    if event.keyCode == 53 {
      close()
      return true
    }
    if voicePhase != .idle { return true }
    if event.modifierFlags.contains(.command) {
      if (page == .preview || page == .copy) && event.charactersIgnoringModifiers == "c" {
        copyResult()
        return true
      }
      let actions = ["v": "paste:", "a": "selectAll:", "c": "copy:", "x": "cut:", "z": "undo:"]
      if let action = actions[event.charactersIgnoringModifiers ?? ""] {
        return NSApp.sendAction(Selector(action), to: nil, from: nil)
      }
      return false
    }
    if acceptingVoice && !typing {
      if event.keyCode == 49, event.modifierFlags.intersection([.control, .option, .shift]).isEmpty
      {
        if !event.isARepeat { beginVoice() }
        return true
      }
      if page == .empty { return false }
      if event.keyCode == 48 {
        NotificationCenter.default.post(name: .init("MarginWrite"), object: nil)
        return true
      }
      if let n = Int(event.characters ?? ""), (1...4).contains(n) {
        start(n - 1)
        return true
      }
    }
    if page == .preview || page == .copy {
      if event.keyCode == 49 && languageTask == .edit {
        clean.toggle()
        resize()
        return true
      }
      if event.keyCode == 48 {
        changeRequest()
        return true
      }
      if [36, 76].contains(event.keyCode) {
        apply()
        return true
      }
    }
    return false
  }
  var isOverChip: Bool {
    chipFocus != nil && chip.isVisible && chip.frame.contains(NSEvent.mouseLocation)
  }
  func prepareChip() {
    chip.hasShadow = false
    chip.acceptsMouseMovedEvents = true
    chip.contentView = TriggerHost(rootView: SelectionTrigger { [weak self] in self?.chipClick() })
  }
  func watch() {
    if let monitor {
      NSEvent.removeMonitor(monitor)
      self.monitor = nil
    }
    hideChip()
    guard floating && !proof else { return }
    prepareChip()
    monitor = NSEvent.addGlobalMonitorForEvents(matching: [.leftMouseUp, .keyDown]) {
      [weak self] e in
      guard let self else { return }
      if e.type == .leftMouseUp && self.isOverChip { return }
      self.hideChip()
      guard e.type == .leftMouseUp, self.trusted, !self.panel.isVisible, !self.transferring,
        self.clipboardSnapshot == nil,
        !Guardrail.skip(
          NSWorkspace.shared.frontmostApplication?.bundleIdentifier ?? "", secure: false,
          automatic: true, block: self.block),
        let f = Focus.current(), !f.text.isEmpty
      else { return }
      self.chipFocus = f
      self.chip.place(SelectionTrigger.panelSize, at: NSEvent.mouseLocation, gap: 0)
      self.chip.orderFrontRegardless()
      self.timer = Timer.scheduledTimer(withTimeInterval: 5, repeats: false) { [weak self] _ in
        self?.hideChip()
      }
    }
  }
  func hideChip() {
    guard chipFocus != nil else { return }
    chip.orderOut(nil)
    timer?.invalidate()
    chipFocus = nil
  }
  @objc func chipClick() {
    // The mouse path never falls back to a synthetic Copy.
    guard !transferring, !panel.isVisible, let f = chipFocus,
      f.valid(requireSelection: true)
    else {
      hideChip()
      return
    }
    anchor = NSEvent.mouseLocation
    focus = f
    begin(f.text)
  }
  func trigger() {
    guard !transferring, clipboardSnapshot == nil else { return }
    if panel.isVisible && page != .welcome && page != .packs {
      panel.makeKeyAndOrderFront(nil)
      return
    }
    guard let host = NSWorkspace.shared.frontmostApplication,
      !Guardrail.skip(
        host.bundleIdentifier ?? "", secure: IsSecureEventInputEnabled(), automatic: false)
    else { return }
    anchor = NSEvent.mouseLocation
    CaptureLog.record(.shortcut)
    guard trusted else {
      show(.denied)
      return
    }
    if panel.isVisible { close() }
    hideChip()
    if let f = Focus.current(trace: true), f.pid == host.processIdentifier, !f.needsCanvasCopy {
      focus = f
      begin(f.text)
      return
    }
    guard Focus.eligible(host), !Focus.secure else { return }
    transferring = true
    Task { @MainActor in
      defer { transferring = false }
      let origin = SourceWindow(host)
      await CommandKey.waitForRelease()
      guard origin.active(in: host) else {
        CaptureLog.record(.focusChanged)
        return
      }
      let captured = await captureCopy(
        on: .general,
        retry: { revision in
          let pressed = origin.pressCopy(in: host, revision: revision)
          CaptureLog.record(.menu, board: .general, menu: pressed)
          return pressed
        }
      ) {
        guard let copy = CommandKey(kVK_ANSI_C), origin.active(in: host) else {
          return false
        }
        CaptureLog.record(.copy, board: .general)
        copy.send(to: host.processIdentifier)
        return true
      }
      guard origin.active(in: host) else {
        CaptureLog.record(.focusChanged)
        return
      }
      guard let captured else {
        CaptureLog.record(.empty)
        show(.empty)
        return
      }
      guard var target = Focus.inspect(host, source: .commandCopy, supplied: captured) else {
        return
      }
      target.origin = origin
      focus = target
      begin(captured.text)
    }
  }
  func clipboard() {
    focus = nil
    begin(mock ? sample : NSPasteboard.general.string(forType: .string) ?? "")
  }
  func begin(_ s: String) {
    input = ""
    do { try Edit.validate(s) } catch {
      problem = error as? Problem ?? .empty
      if !proof && problem == .empty { CaptureLog.record(.empty) }
      show(problem == .empty ? .empty : .failure)
      return
    }
    input = s
    if key == nil { setup() } else { show(.choose) }
  }
  @objc func rewrite(
    _ b: NSPasteboard, userData: String?, error: AutoreleasingUnsafeMutablePointer<NSString?>
  ) {
    guard !transferring, clipboardSnapshot == nil,
      !panel.isVisible || page == .welcome || page == .packs,
      let selection = Selection(b.string(forType: .string), range: nil)
    else { return }
    let host = proof ? NSRunningApplication.current : NSWorkspace.shared.frontmostApplication
    guard let host,
      proof
        || !Guardrail.skip(
          host.bundleIdentifier ?? "", secure: IsSecureEventInputEnabled(), automatic: false)
    else { return }
    anchor = NSEvent.mouseLocation
    // Capture the string now. The caller owns the Services board after this method returns.
    transferring = true
    DispatchQueue.main.async {
      defer { self.transferring = false }
      let target =
        self.proof
        ? Focus(host: host, element: nil, selection: selection, editable: false, source: .service)
        : Focus.inspect(host, source: .service, supplied: selection)
      guard let target else { return }
      self.focus = target
      self.begin(selection.text)
    }
  }
  func changeRequest() {
    if speechTranslation {
      input = ""
      instruction = ""
      show(.empty)
    } else {
      show(.choose)
    }
  }

  func start(_ i: Int) {
    guard voicePhase == .idle, page != .waiting,
      i != 4 || !instruction.trimmingCharacters(in: .whitespaces).isEmpty
    else { return }
    guard let key else {
      setup()
      return
    }
    copyFailed = false
    preset = i
    let edit = Edit(input, i, instruction)
    languageTask = edit.task
    serial += 1
    let id = serial
    show(.waiting)
    work = Task { @MainActor [provider, selectedModel, mock] in
      do {
        let s = try await edit.run(key: key, model: selectedModel, provider: provider, mock: mock)
        guard id == serial else { return }
        output = s
        if edit.task == .meaning || speechTranslation {
          show(.copy)
          return
        }
        if s == input && editable {
          show(.unchanged)
          return
        }
        spans = edit.task == .edit ? Span.diff(input, s) : []
        switch ResultAction.decide(editable: editable, preset: i) {
        case .replaceNow: apply()
        case .review: show(.preview)
        case .copy: show(.copy)
        }
      } catch {
        guard id == serial else { return }
        problem = error as? Problem ?? Problem.network(error)
        show(.failure)
      }
    }
  }
  func copyResult() {
    guard page == .preview || page == .copy, !output.isEmpty else { return }
    let board = proof ? proofBoard : NSPasteboard.general
    board.clearContents()
    guard board.setString(output, forType: .string) else {
      copyFailed = true
      show(.copy)
      return
    }
    let editID = serial
    show(.copied)
    DispatchQueue.main.asyncAfter(deadline: .now() + 0.65) {
      if self.serial == editID && self.page == .copied { self.close() }
    }
  }
  func apply() {
    if page == .copy || !editable {
      copyResult()
      return
    }
    if proof {
      proofReplacement = output
      close()
      return
    }
    guard !transferring, let target = focus, Focus.eligible(target.host),
      target.origin?.active(in: target.host) != false
    else {
      show(.copy)
      return
    }
    panel.orderOut(nil)
    target.host.activate(options: [])
    if let window = target.origin?.window {
      AXUIElementPerformAction(window, kAXRaiseAction as CFString)
    }
    transferring = true
    let editID = serial
    Task { @MainActor in
      try? await Task.sleep(nanoseconds: 50_000_000)
      await CommandKey.waitForRelease()
      self.transferring = false
      guard self.serial == editID else { return }
      self.paste(into: target)
    }
  }
  private func paste(into target: Focus) {
    let board = NSPasteboard.general
    guard target.editable, target.valid(), let saved = Snapshot(board),
      let paste = CommandKey(kVK_ANSI_V),
      target.valid(), board.changeCount == saved.revision
    else {
      show(.copy)
      return
    }
    board.clearContents()
    guard board.setString(output, forType: .string) else {
      saved.restore(board, ifOwned: board.changeCount)
      show(.copy)
      return
    }
    clipboardSnapshot = (saved, board.changeCount)
    paste.send(to: target.pid)
    close()
    DispatchQueue.main.asyncAfter(deadline: .now() + 0.28) { self.restore() }
  }
  func restore() {
    if let (saved, version) = clipboardSnapshot { saved.restore(.general, ifOwned: version) }
    clipboardSnapshot = nil
  }
  func verify() {
    print("ready")
    fflush(stdout)
    Task { @MainActor in await exercise() }
  }
}
