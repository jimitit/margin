import AppKit
import ServiceManagement

struct Onboarding: Equatable {
  static let destination = "/Applications/Margin.app"
  static func shouldOpen(completed: Bool, hasKey: Bool) -> Bool { !completed && !hasKey }
  var path = Bundle.main.bundlePath
  var installed: Bool { path == Self.destination }
  var allowed = false
  var skipped = false
  var tested = false
  var ready: Bool { installed && (allowed || skipped) && tested }
  var saved = false
  var sentence = "The files is ready."
  var busy = false
  var login = false
  var approval = false
  var message = ""

  enum InstallError: Error { case registration }

  static func install() throws {
    let manager = FileManager.default
    let target = URL(fileURLWithPath: destination)
    let staging = target.deletingLastPathComponent().appendingPathComponent(".Margin-\(UUID()).app")
    defer { try? manager.removeItem(at: staging) }
    try manager.copyItem(at: Bundle.main.bundleURL, to: staging)
    if manager.fileExists(atPath: destination) {
      guard try target.resourceValues(forKeys: [.isSymbolicLinkKey]).isSymbolicLink != true,
        Bundle(url: target)?.bundleIdentifier == "in.jimit.Margin"
      else { throw CocoaError(.fileWriteFileExists) }
      _ = try manager.replaceItemAt(target, withItemAt: staging, options: .usingNewMetadataOnly)
    } else {
      try manager.moveItem(at: staging, to: target)
    }
    for (tool, arguments) in [
      (
        "/System/Library/Frameworks/CoreServices.framework/Frameworks/LaunchServices.framework/Support/lsregister",
        ["-f", destination]
      ),
      ("/System/Library/CoreServices/pbs", ["-update"]),
    ] {
      let process = Process()
      process.executableURL = URL(fileURLWithPath: tool)
      process.arguments = arguments
      try process.run()
      process.waitUntilExit()
      guard process.terminationStatus == 0 else { throw InstallError.registration }
    }
  }
}

extension Controller {
  func openGuide() {
    draft = ""
    guide = Onboarding()
    guide.saved = key != nil
    refreshGuide()
    show(.welcome)
  }

  func refreshGuide() {
    guard !mock else { return }
    let allowed = AXIsProcessTrusted()
    if guide.allowed != allowed {
      guide.allowed = allowed
      watch()
    }
    let status = SMAppService.mainApp.status
    let approval = status == .requiresApproval
    if guide.approval != approval { guide.approval = approval }
    if guide.login != (status == .enabled) { guide.login = status == .enabled }
  }

  func moveToApplications() {
    if mock {
      guide.path = Onboarding.destination
      return
    }
    guard
      !NSRunningApplication.runningApplications(withBundleIdentifier: "in.jimit.Margin")
        .contains(where: { $0.bundleURL?.path == Onboarding.destination })
    else {
      guide.message = "Quit the copy in Applications first, then try again."
      return
    }
    transferring = true
    guide.busy = true
    guide.message = "Installing Margin…"
    Task { @MainActor in
      do {
        try await Task.detached { try Onboarding.install() }.value
        _ = hotkey.bind(-1)
        let config = NSWorkspace.OpenConfiguration()
        config.createsNewApplicationInstance = true
        _ = try await NSWorkspace.shared.openApplication(
          at: URL(fileURLWithPath: Onboarding.destination), configuration: config)
        quit()
      } catch {
        transferring = false
        bind()
        guide.busy = false
        guide.message =
          "Setup couldn’t finish. Drag Margin to Applications in Finder and open it there."
      }
    }
  }

  func allowAccess() {
    if mock {
      guide.allowed = true
      return
    }
    _ = AXIsProcessTrustedWithOptions(
      [kAXTrustedCheckOptionPrompt.takeUnretainedValue() as String: true] as CFDictionary)
    NSWorkspace.shared.open(
      URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Accessibility")!)
  }

  func setLogin(_ enabled: Bool) {
    if mock {
      guide.login = enabled
      return
    }
    do {
      if enabled {
        try SMAppService.mainApp.register()
      } else {
        try SMAppService.mainApp.unregister()
      }
      refreshGuide()
      if guide.approval { SMAppService.openSystemSettingsLoginItems() }
    } catch {
      guide.message = "Check Margin in System Settings → Login Items."
    }
  }

  func testGrammar() {
    guard !guide.busy else { return }
    let value = draft.trimmingCharacters(in: .whitespacesAndNewlines)
    guard let token = value.isEmpty ? key : value else {
      guide.message = "Enter a key first."
      return
    }
    guide.busy = true
    guide.tested = false
    guide.message = ""
    guideTask = Task { @MainActor [provider, selectedModel, mock, sentence = guide.sentence] in
      defer { if !Task.isCancelled { self.guide.busy = false } }
      do {
        let result = try await withThrowingTaskGroup(of: String.self) { group in
          group.addTask {
            try await Edit(sentence, 0).run(
              key: token, model: selectedModel, provider: provider, mock: mock)
          }
          group.addTask {
            try await Task.sleep(for: .seconds(3))
            throw Problem.timeout
          }
          defer { group.cancelAll() }
          return try await group.next()!
        }
        guard !Task.isCancelled else { return }
        guard value.isEmpty || mock || Vault.save(value, provider) else {
          self.guide.message = "Test passed, but Keychain couldn’t save the key."
          return
        }
        if mock { self.demoKeys.insert(provider) }
        self.draft = ""
        self.guide.saved = true
        self.guide.sentence = result
        self.guide.tested = true
      } catch {
        guard !Task.isCancelled else { return }
        let problem = error as? Problem ?? Problem.network(error)
        self.guide.message =
          problem == .timeout
          ? "No reply in 3 seconds. Try again or save in Settings." : problem.rawValue
      }
    }
  }

  func finishGuide() {
    guard guide.ready else { return }
    remember(true, "onboardingComplete")
    close()
  }
}
