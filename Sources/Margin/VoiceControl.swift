import AVFoundation
import Cocoa

enum VoicePhase: Equatable {
  case idle, permission, listening, processing, heard
}

extension Controller {
  func cancelVoice(_ message: String = "") {
    voiceTimer?.invalidate()
    voiceTimer = nil
    voice?.stop()
    voice = nil
    voicePhase = .idle
    voiceMessage = message
    transcript = ""
    if presented { resize() }
  }

  func beginVoice() {
    guard voicePhase == .idle, page == .choose, !typing, presented else { return }
    voiceMessage = ""
    if !proof {
      switch AVCaptureDevice.authorizationStatus(for: .audio) {
      case .notDetermined:
        voicePhase = .permission
        let id = serial
        AVCaptureDevice.requestAccess(for: .audio) { granted in
          DispatchQueue.main.async { [weak self] in
            guard let self, id == self.serial, self.page == .choose,
              self.voicePhase == .permission
            else { return }
            self.cancelVoice(granted ? "Microphone ready. Hold Space again." : Self.micDenied)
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
    guard let models = Bundle.main.resourceURL?.appendingPathComponent("Models") else {
      cancelVoice(VoiceError.model.rawValue)
      return
    }
    let capture = VoiceCapture(voiceLanguage, models: models)
    voice = capture
    do {
      if !proof { try capture.record() }
      voicePhase = .listening
      voiceTimer = Timer.scheduledTimer(withTimeInterval: 20, repeats: false) { [weak self] _ in
        self?.cancelVoice("Try a shorter command. Hold Space for up to 20 seconds.")
      }
    } catch { cancelVoice(VoiceError.audio.rawValue) }
    resize()
  }

  static let micDenied = "Allow Margin in System Settings → Privacy & Security → Microphone."

  func releaseVoice() {
    guard voicePhase == .listening, let capture = voice else { return }
    voiceTimer?.invalidate()
    voicePhase = .processing
    capture.finish { [weak self, weak capture] result in
      guard let self, let capture, self.voice === capture, self.voicePhase == .processing,
        self.presented, self.page == .choose
      else { return }
      switch result {
      case .failure(let error): self.cancelVoice(error.rawValue)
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
        self.page == .choose
      else { return }
      self.voicePhase = .idle
      self.instruction = command.index == 4 ? command.transcript : ""
      self.start(command.index)
    }
  }

  @objc func lostPanelFocus() {
    if !proof && [.listening, .processing, .heard].contains(voicePhase) { close() }
  }
}
