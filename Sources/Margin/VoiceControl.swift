import AVFoundation
import Cocoa

enum VoicePhase: Equatable {
  case idle, permission, starting, listening, processing, heard
}

extension Controller {
  func cancelVoice(_ message: String = "") {
    voiceTimer?.invalidate()
    voiceTimer = nil
    voice?.stop()
    voice = nil
    handsFree = false
    voicePhase = .idle
    voiceMessage = message
    transcript = ""
    if presented { resize() }
  }

  func speakEnglish() {
    guard voicePhase == .idle else { return }
    input = ""
    instruction = ""
    focus = nil
    show(.empty)
    beginVoice(click: true)
  }

  func beginVoice(click: Bool = false) {
    guard voicePhase == .idle, acceptingVoice, click || !typing, presented else { return }
    guard key != nil else {
      setup()
      return
    }
    guard packTask == nil else { return }
    let requested = (detectedPack ?? voiceLanguage).asset
    let required = VoiceAsset.shared + (requested.map { [$0] } ?? [])
    if required.contains(where: { !store.contains($0) }) {
      voiceMessage = ""
      download(required)
      return
    }
    detectedPack = nil
    handsFree = click
    voiceMessage = ""
    if !proof {
      switch AVCaptureDevice.authorizationStatus(for: .audio) {
      case .notDetermined:
        voicePhase = .permission
        let id = serial
        AVCaptureDevice.requestAccess(for: .audio) { granted in
          DispatchQueue.main.async { [weak self] in
            guard let self, id == self.serial, self.acceptingVoice,
              self.voicePhase == .permission
            else { return }
            self.cancelVoice(
              granted ? "Microphone ready. Tap the mic or hold Space." : Self.micDenied)
            self.panel.makeKeyAndOrderFront(nil)
          }
        }
        return
      case .authorized: break
      default:
        cancelVoice(Self.micDenied)
        return
      }
    }
    let models = store.folder
    let onPause: (VoiceCapture) -> Void = { [weak self] capture in
      guard let self, self.voice === capture, self.handsFree else { return }
      self.releaseVoice()
    }
    let capture = VoiceCapture(voiceLanguage, models: models, onPause: click ? onPause : nil)
    voice = capture
    voicePhase = .starting
    if proof {
      microphoneReady(true)
    } else {
      voiceTimer = Timer.scheduledTimer(withTimeInterval: 5, repeats: false) {
        [weak self, weak capture] _ in
        guard let self, let capture, self.voice === capture, self.voicePhase == .starting else {
          return
        }
        self.cancelVoice("The microphone didn’t start. Check Microphone in Settings and try again.")
      }
      capture.record(Microphone(preferBuiltIn: preferBuiltIn)) { [weak self, weak capture] ready in
        guard let self, let capture, self.voice === capture, self.voicePhase == .starting else {
          return
        }
        self.microphoneReady(ready)
      }
    }
    resize()
  }

  private func microphoneReady(_ ready: Bool) {
    voiceTimer?.invalidate()
    guard ready else {
      cancelVoice(VoiceError.audio.rawValue)
      return
    }
    voicePhase = .listening
    voiceTimer = Timer.scheduledTimer(withTimeInterval: 20, repeats: false) { [weak self] _ in
      self?.cancelVoice("Try a shorter command. The limit is 20 seconds.")
    }
    resize()
  }

  static let micDenied = "Allow Margin in System Settings → Privacy & Security → Microphone."

  func releaseVoice() {
    if voicePhase == .starting {
      cancelVoice()
      return
    }
    guard voicePhase == .listening, let capture = voice else { return }
    voiceTimer?.invalidate()
    voicePhase = .processing
    capture.finish { [weak self, weak capture] result in
      guard let self, let capture, self.voice === capture, self.voicePhase == .processing,
        self.presented, self.acceptingVoice
      else { return }
      switch result {
      case .failure(let error):
        if case .needsPack(let language) = error { self.detectedPack = language }
        self.cancelVoice(error.rawValue)
      case .success(let command): self.heard(command)
      }
    }
  }

  func heard(_ command: VoiceCommand) {
    voice = nil
    voicePhase = .heard
    transcript = command.transcript
    resize()
    let id = serial
    work = Task { @MainActor [weak self] in
      do { try await Task.sleep(nanoseconds: 650_000_000) } catch { return }
      guard let self, self.serial == id, self.voicePhase == .heard, self.presented,
        self.acceptingVoice
      else { return }
      self.voicePhase = .idle
      if self.page == .empty {
        self.speechTranslation = true
        self.focus = nil
        self.input = command.transcript
        self.instruction = "Translate the spoken text into natural English."
        self.start(4)
      } else {
        self.instruction = command.index == 4 ? command.transcript : ""
        self.start(command.index)
      }
    }
  }

  @objc func lostPanelFocus() {
    if !proof && [.starting, .listening, .processing, .heard].contains(voicePhase) { close() }
  }
}
