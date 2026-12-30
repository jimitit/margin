import AVFoundation
import SwiftUI

extension Controller {
  @objc private func proveService(_ board: NSPasteboard) {
    var failure: NSString?
    rewrite(board, userData: nil, error: &failure)
  }
  @MainActor func exercise() async {
    let dir = URL(fileURLWithPath: args.last!, isDirectory: true)
    func pause(_ ms: UInt64 = 100) async { try? await Task.sleep(nanoseconds: ms * 1_000_000) }
    func shot(_ name: String) async {
      await pause()
      guard let v = panel.contentView else {
        print("No panel for", name)
        return
      }
      fputs("capture \(name) \(v.bounds)\n", stderr)
      v.layoutSubtreeIfNeeded()
      let rep = v.bitmapImageRepForCachingDisplay(in: v.bounds)!
      v.cacheDisplay(in: v.bounds, to: rep)
      try! rep.representation(using: .png, properties: [:])!.write(
        to: dir.appendingPathComponent(name + ".png"))
    }
    func press(
      _ code: UInt16, _ char: String = "", type: NSEvent.EventType = .keyDown,
      flags: NSEvent.ModifierFlags = []
    ) {
      let e = NSEvent.keyEvent(
        with: type, location: .zero, modifierFlags: flags, timestamp: 0,
        windowNumber: panel.windowNumber, context: nil, characters: char,
        charactersIgnoringModifiers: char, isARepeat: false, keyCode: code)!
      NSApp.sendEvent(e)
    }
    anchor = NSPoint(
      x: NSScreen.main!.visibleFrame.midX - 165, y: NSScreen.main!.visibleFrame.midY + 180)
    panel.appearance = NSAppearance(named: .aqua)
    if args.contains("--download-proof") {
      let cache = dir.appendingPathComponent("models-" + UUID().uuidString)
      store = ModelStore(folder: cache)
      startPackSetup()
      await shot("setup")
      var captured = false
      while packTask != nil {
        if !captured, let file = packs.current, !VoiceAsset.shared.contains(file),
          packs.fraction > 0.05 && packs.fraction < 0.95
        {
          await shot("download")
          captured = true
        }
        await pause(50)
      }
      print("Setup result", packs.message, "progress captured", captured, cache.path)
      for asset in VoiceAsset.allCases {
        print(asset.rawValue, (try? asset.read(in: cache).count) ?? 0)
      }
      if packs.installed.count == VoiceAsset.allCases.count {
        settings()
        await shot("settings")
        manage(.gu)
        demoKeys.insert(provider)
        voiceLanguage = .gu
        show(.empty)
        press(49, " ")
        await pause(300)
        await shot("fallback")
        await packTask?.value
        print(
          "Hold fallback", voicePhase, voiceMessage, "mic off", voice == nil,
          "verified", (try? VoiceAsset.gu.read(in: cache)) != nil)
      } else {
        await shot("failed")
      }
      quit()
      return
    }
    if let index = args.firstIndex(of: "--voice-fixtures"), index + 1 < args.count {
      let fixtures = URL(fileURLWithPath: args[index + 1], isDirectory: true)
      let hostMode = args.contains("--voice-host")
      demoKeys.insert(provider)
      print("AX trusted", AXIsProcessTrusted(), "shortcut", notice.isEmpty)
      fflush(stdout)
      if hostMode {
        // Wait for a real shortcut. Proof mode never pastes into the source application.
        for _ in 0..<600 where page != .choose { await pause(100) }
        guard page == .choose, let focus else {
          print("No host selection", page)
          quit()
          return
        }
        print(
          "Host", focus.host.bundleIdentifier ?? "", "source", focus.source,
          "Docs", focus.element.map { focus.origin?.docsEditor(containing: $0) == true } ?? false,
          "length", input.count, "editable", focus.editable)
      } else {
        focus = Focus(
          host: .current, element: nil, selection: Selection(sample, range: nil)!,
          editable: true, source: .accessibility)
        begin(sample)
      }
      let selection = input
      let savedFocus = focus
      await shot("chooser")
      for language in VoiceLanguage.supported {
        if page != .choose || !presented {
          focus = savedFocus
          begin(selection)
        }
        voiceLanguage = args.contains("--auto") ? .auto : language
        await pause()
        press(49, " ")
        guard voicePhase == .listening, let capture = voice else {
          print("Space did not start", voicePhase, "typing", typing)
          quit()
          return
        }
        let code = language.rawValue
        if language == .en { await shot("listening") }
        do {
          let file = try AVAudioFile(forReading: fixtures.appendingPathComponent(code + ".wav"))
          let buffer = AVAudioPCMBuffer(pcmFormat: file.processingFormat, frameCapacity: 1024)!
          let start = ProcessInfo.processInfo.systemUptime
          while file.framePosition < file.length {
            try file.read(into: buffer)
            let time = start + Double(file.framePosition) / file.processingFormat.sampleRate
            let wait = max(0, time - ProcessInfo.processInfo.systemUptime)
            try await Task.sleep(nanoseconds: UInt64(wait * 1e9))
            capture.enqueue(buffer)
          }
        } catch {
          print("Fixture read failed", code)
          quit()
          return
        }
        let released = ProcessInfo.processInfo.systemUptime
        press(49, " ", type: .keyUp)
        for _ in 0..<5000 where voicePhase == .processing { await pause(5) }
        let latency = ProcessInfo.processInfo.systemUptime - released
        print(code, "release to transcript", latency, transcript, voiceMessage)
        fflush(stdout)
        guard voicePhase == .heard else {
          quit()
          return
        }
        await shot(code + "-transcript")
        await work?.value
        await work?.value
        print(
          code, "preset", preset, "result", presented ? String(describing: page) : "closed",
          "simulated replacement", proofReplacement != nil)
        if !hostMode && presented { await shot(code + "-result") }
        proofReplacement = nil
        close()
      }
      focus = savedFocus
      begin(selection)
      await pause()
      press(49, " ")
      press(53)
      print("Esc cancelled", !presented && voice == nil && voicePhase == .idle)
      if !hostMode && args.contains("--auto") {
        settings()
        await shot("speech-settings")
        speakEnglish()
        await shot("speech-click")
        guard let capture = voice, handsFree, page == .empty else {
          quit()
          return
        }
        do {
          let file = try AVAudioFile(forReading: fixtures.appendingPathComponent("gu.wav"))
          let buffer = AVAudioPCMBuffer(pcmFormat: file.processingFormat, frameCapacity: 1024)!
          while file.framePosition < file.length {
            try file.read(into: buffer)
            capture.enqueue(buffer)
          }
          buffer.frameLength = buffer.frameCapacity
          buffer.floatChannelData![0].initialize(repeating: 0, count: 1024)
          for _ in 0..<48 { capture.enqueue(buffer) }
        } catch {
          print("Speech fixture error")
          quit()
          return
        }
        for _ in 0..<400 where voicePhase == .listening || voicePhase == .processing {
          await pause(50)
        }
        await work?.value
        await work?.value
        print(
          "Auto-stop English translation",
          page == .copy && speechTranslation && languageTask == .translation && input == transcript
            && input.contains("અનુવાદ"))
        close()
        begin("Khanjvalvu")
        instruction = "What do you mean by these in English?"
        start(4)
        await work?.value
        print("Meaning routed to copy only", page == .copy && languageTask == .meaning)
        close()
      }
      fflush(stdout)
      quit()
      return
    }
    if args.contains("--trigger-only") {
      await captureTrigger(in: dir, at: anchor)
      quit()
      return
    }
    openGuide()
    if args.contains("--onboarding-only") {
      if !guide.installed { moveToApplications() }
      draft = "discard on switch"
      provider = .deepSeek
      precondition(draft.isEmpty && !guide.saved && selectedModel == "deepseek-chat")
      await shot("14-onboarding")
      panel.appearance = NSAppearance(named: .darkAqua)
      await shot("14-onboarding-dark")
      panel.appearance = NSAppearance(named: .aqua)
      guide.skipped = true
      draft = "dummy"
      testGrammar()
      await guideTask?.value
      precondition(guide.ready && guide.sentence == "The files are ready." && draft.isEmpty)
      finishGuide()
      precondition(!presented)
      settings()
      floating = true
      await shot("03-settings")
      panel.appearance = NSAppearance(named: .darkAqua)
      await shot("03-settings-dark")
      provider = .openRouter
      precondition(key == nil)
      provider = .deepSeek
      openGuide()
      precondition(guide.saved && !guide.tested)
      close()
      print("Offline setup, test, finish and reopen passed")
      fflush(stdout)
      quit()
      return
    }
    await shot("01-first-launch")
    setup()
    await shot("02-keychain")
    draft = "dummy"
    save()
    for i in Shortcut.choices.indices { shortcut = i }
    shortcut = Shortcut.defaultIndex
    provider = .openRouter
    for value in Edit.models { model = value }
    provider = .anthropic
    model = Edit.models[0]
    floating = true
    if !args.contains("--docs") { block += ", demo" }
    await pause(350)
    await shot("03-settings")
    block = Guardrail.excluded
    floating = false
    await captureTrigger(in: dir, at: anchor)
    show(.denied)
    await shot("04-accessibility-denied")
    access()
    begin(" ")
    await shot("05-empty")
    clipboard()
    await shot("06-clipboard")
    func editor() {
      focus = Focus(
        host: .current, element: nil, selection: Selection(sample, range: nil)!, editable: true,
        source: .accessibility)
    }
    editor()
    show(.choose)
    await shot("06-bar-light")
    panel.appearance = NSAppearance(named: .darkAqua)
    await shot("07-bar-dark")
    panel.appearance = NSAppearance(named: .aqua)
    for i in 0...4 {
      editor()
      begin(sample)
      if i == 4 {
        press(48)
        await pause()
        precondition(typing)
        instruction = "make firmer"
        start(i)
      } else {
        press(UInt16(18 + i), String(i + 1))
      }
      precondition(page == .waiting)
      start(2)
      if i == 1 { await shot("08-waiting") }
      await pause(350)
      if i == 0 {
        precondition(proofReplacement?.contains("the files") == true)
        proofReplacement = nil
        continue
      }
      precondition(page == .preview)
      await shot("09-diff-\(i)")
      if i == 1 {
        panel.appearance = NSAppearance(named: .darkAqua)
        await shot("10-diff-dark")
        press(49)
        precondition(clean)
        await shot("10-reading")
        press(49)
        panel.appearance = NSAppearance(named: .aqua)
        press(48)
        precondition(page == .choose)
        start(i)
        await pause(350)
      }
      press(36)
      precondition(proofReplacement != nil)
      proofReplacement = nil
    }
    editor()
    begin(sample)
    start(1)
    await pause(350)
    press(8, "c", flags: .command)
    precondition(
      page == .copied && proofBoard.string(forType: .string) == output && proofReplacement == nil)
    await shot("09-copied")
    await pause(700)
    precondition(!panel.isVisible)
    let board = NSPasteboard.withUniqueName()
    board.setString(sample, forType: .string)
    let revision = board.changeCount
    proveService(board)
    precondition(!panel.isVisible && board.changeCount == revision)
    await pause()
    precondition(page == .choose && !editable)
    press(18, "1")
    await pause(350)
    precondition(page == .copy && proofReplacement == nil)
    await shot("09-service-read-only")
    press(36)
    precondition(page == .copied && proofBoard.string(forType: .string) == output)
    precondition(board.changeCount == revision && proofReplacement == nil)
    board.releaseGlobally()
    close()
    focus = Focus(
      host: .current, element: nil, selection: Selection(sample, range: nil)!, editable: false,
      source: .accessibility)
    begin(sample)
    start(0)
    await pause(350)
    precondition(page == .copy && proofReplacement == nil)
    close()
    clipboard()
    start(1)
    press(53)
    await pause(350)
    precondition(!panel.isVisible)
    clipboard()
    start(0)
    await pause(350)
    precondition(page == .copy)
    await shot("11-copy")
    apply()
    close()
    editor()
    begin("નમસ્તે @Mira 👋 `code` https://example.org")
    start(0)
    await pause(350)
    precondition(page == .unchanged)
    await shot("12-unchanged")
    close()
    begin(String(repeating: "teh a ", count: 1666) + "test")
    precondition(page == .choose && input.count == 10000)
    start(1)
    await pause(750)
    precondition(page == .copy)
    precondition(clean)
    await shot("11-long")
    begin(sample)
    for p in Problem.allCases where p != .empty {
      problem = p
      show(.failure)
      await shot("13-\(String(describing:p))")
    }
    problem = .offline
    show(.failure)
    start(preset)
    await pause(400)
    precondition(page == .copy)
    close()
    status.button?.performClick(nil)
    precondition(page == .settings)
    toggle()
    precondition(!panel.isVisible)
    proofBoard.releaseGlobally()
    print("UI checks passed")
    fflush(stdout)
    for _ in 0..<240 {
      if FileManager.default.fileExists(atPath: dir.appendingPathComponent("exit").path) { break }
      await pause()
    }
    quit()
  }

  @MainActor private func captureTrigger(in dir: URL, at point: NSPoint) async {
    prepareChip()
    chip.place(SelectionTrigger.panelSize, at: point)
    chip.orderFrontRegardless()
    defer { chip.orderOut(nil) }
    for dark in [false, true] {
      chip.appearance = NSAppearance(named: dark ? .darkAqua : .aqua)
      try? await Task.sleep(nanoseconds: 250_000_000)
      let view = chip.contentView!
      view.layoutSubtreeIfNeeded()
      let capture = view.bitmapImageRepForCachingDisplay(in: view.bounds)!
      view.cacheDisplay(in: view.bounds, to: capture)
      let scale = chip.backingScaleFactor
      let name = dark ? "dark" : "light"
      print("Trigger", name, scale, capture.pixelsWide, capture.pixelsHigh)
      // Composite the live panel pixels at native scale without capturing the user's desktop.
      let width = Int(120 * scale)
      let height = Int(96 * scale)
      let image = NSBitmapImageRep(
        bitmapDataPlanes: nil, pixelsWide: width, pixelsHigh: height,
        bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true, isPlanar: false,
        colorSpaceName: .deviceRGB,
        bytesPerRow: 0, bitsPerPixel: 0)!
      NSGraphicsContext.saveGraphicsState()
      NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: image)
      (dark ? NSColor(srgbRed: 0.10, green: 0.10, blue: 0.12, alpha: 1) : NSColor.white).setFill()
      NSRect(x: 0, y: 0, width: width, height: height).fill()
      NSGraphicsContext.current!.cgContext.draw(
        capture.cgImage!,
        in: NSRect(
          x: (width - capture.pixelsWide) / 2, y: (height - capture.pixelsHigh) / 2,
          width: capture.pixelsWide, height: capture.pixelsHigh))
      NSGraphicsContext.restoreGraphicsState()
      try! image.representation(using: .png, properties: [:])!.write(
        to: dir.appendingPathComponent("trigger-icon-\(name).png"))
    }
  }
}
