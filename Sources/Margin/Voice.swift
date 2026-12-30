import AVFoundation
import CTinyASR

enum VoiceLanguage: String, CaseIterable {
  case en, hi, gu
  var name: String {
    switch self {
    case .en: return "English"
    case .hi: return "हिन्दी"
    case .gu: return "ગુજરાતી"
    }
  }
  var pack: String {
    switch self {
    case .en: return "en-ru-uk.tzf"
    case .hi: return "hi-mr-ur.tzf"
    case .gu: return "gu-bn-pa-si-or-as.tzf"
    }
  }
}

struct VoiceCommand {
  let transcript: String
  let index: Int

  init?(_ text: String) {
    transcript = text.trimmingCharacters(in: .whitespacesAndNewlines)
    let phrase = transcript.lowercased()
      .trimmingCharacters(in: .punctuationCharacters.union(.whitespacesAndNewlines))
      .split(whereSeparator: { $0.isWhitespace }).joined(separator: " ")
    guard phrase.contains(where: { $0.isLetter || $0.isNumber }) else { return nil }
    switch phrase {
    case "fix grammar", "fix the grammar", "fix grammar only", "correct grammar",
      "व्याकरण ठीक करो", "व्याकरण सुधारो", "વ્યાકરણ સુધારો":
      index = 0
    case "clean and crisp", "clean & crisp": index = 1
    case "client ready", "client-ready": index = 2
    case "shorten", "shorten it", "make it shorter", "please make it shorter",
      "इसे छोटा करो", "ટૂંકું કરો", "આને ટૂંકું કરો":
      index = 3
    default: index = 4
    }
  }
}

enum VoiceError: String, Error {
  case model = "Couldn’t load voice commands. Reinstall Margin or use the menu."
  case audio = "Check your microphone input and try again."
  case silence = "No speech detected. Hold Space and try again."
}

// One serial worker owns both native handles and the stateful sample rate converter.
final class SpeechStream {
  private let model: OpaquePointer
  private let session: OpaquePointer
  private let format = AVAudioFormat(standardFormatWithSampleRate: 16000, channels: 1)!
  private var converter: AVAudioConverter?
  private var audibleSamples = 0
  private var words: [String] = []

  init(_ language: VoiceLanguage, models: URL) throws {
    let path = models.appendingPathComponent(language.pack).path
    let detector = models.appendingPathComponent("silero_vad.onnx").path
    guard let model = tinyasr_load_file(path, detector, nil, 0) else { throw VoiceError.model }
    tinyasr_set_threads(model, 4)
    guard let session = tinyasr_session_new(model, language.rawValue, nil, 4, 0, nil, 0) else {
      tinyasr_free(model)
      throw VoiceError.model
    }
    self.model = model
    self.session = session
  }
  deinit {
    tinyasr_session_free(session)
    tinyasr_free(model)
  }

  private struct Event: Decodable {
    struct Word: Decodable { let text: String }
    let type: String
    let words: [Word]?
  }
  private func consume(_ json: UnsafePointer<CChar>?) throws {
    guard let json,
      let events = try? JSONDecoder().decode(
        [Event].self, from: Data(bytes: json, count: strlen(json)))
    else { throw VoiceError.model }
    for event in events where event.type == "commit" {
      words += (event.words ?? []).map(\.text)
    }
  }

  func accept(_ buffer: AVAudioPCMBuffer) throws {
    if converter == nil { converter = AVAudioConverter(from: buffer.format, to: format) }
    guard let converter, converter.inputFormat == buffer.format else { throw VoiceError.audio }
    try convert(buffer, with: converter)
  }
  private func convert(_ buffer: AVAudioPCMBuffer?, with converter: AVAudioConverter) throws {
    guard let pcm = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: 512) else {
      throw VoiceError.audio
    }
    var next = buffer
    while true {
      var error: NSError?
      let status = converter.convert(to: pcm, error: &error) { _, state in
        if let input = next {
          next = nil
          state.pointee = .haveData
          return input
        }
        state.pointee = buffer == nil ? .endOfStream : .noDataNow
        return nil
      }
      guard status != .error, let samples = pcm.floatChannelData else { throw VoiceError.audio }
      if pcm.frameLength > 0 {
        // Very short silent clips can produce a spurious token in some packs.
        for i in 0..<Int(pcm.frameLength) where abs(samples[0][i]) > 0.003 {
          audibleSamples += 1
        }
        try consume(tinyasr_session_push(session, samples[0], Int(pcm.frameLength)))
      }
      if status != .haveData || pcm.frameLength == 0 { return }
    }
  }

  func finish() throws -> VoiceCommand {
    if let converter { try convert(nil, with: converter) }
    guard audibleSamples >= 320 else { throw VoiceError.silence }
    try consume(tinyasr_session_finish(session))
    guard let command = VoiceCommand(words.joined(separator: " ")) else { throw VoiceError.silence }
    return command
  }
}

final class VoiceCapture {
  private static let queue = DispatchQueue(label: "in.jimit.Margin.speech", qos: .userInitiated)
  private var engine: AVAudioEngine?
  // Accessed only on queue. Weak queue captures drop pending audio on cancellation.
  private var stream: SpeechStream?
  private var failure: VoiceError?

  init(_ language: VoiceLanguage, models: URL) {
    Self.queue.async { [weak self] in
      do {
        let stream = try SpeechStream(language, models: models)
        self?.stream = stream
      } catch { self?.failure = .model }
    }
  }

  func record() throws {
    let engine = AVAudioEngine()
    let input = engine.inputNode
    let format = input.outputFormat(forBus: 0)
    guard format.sampleRate > 0, format.channelCount > 0 else { throw VoiceError.audio }
    input.installTap(onBus: 0, bufferSize: 1024, format: format) { [weak self] buffer, _ in
      self?.enqueue(buffer)
    }
    self.engine = engine
    do { try engine.start() } catch {
      stop()
      throw VoiceError.audio
    }
  }
  func stop() {
    engine?.inputNode.removeTap(onBus: 0)
    engine?.stop()
    engine = nil
  }

  // Neither AVAudioEngine nor a fixture reader needs to retain its buffer.
  func enqueue(_ buffer: AVAudioPCMBuffer) {
    guard buffer.frameLength > 0,
      let copy = AVAudioPCMBuffer(pcmFormat: buffer.format, frameCapacity: buffer.frameLength)
    else { return }
    copy.frameLength = buffer.frameLength
    let source = UnsafeMutableAudioBufferListPointer(buffer.mutableAudioBufferList)
    let target = UnsafeMutableAudioBufferListPointer(copy.mutableAudioBufferList)
    for i in source.indices {
      memcpy(target[i].mData!, source[i].mData!, Int(source[i].mDataByteSize))
    }
    Self.queue.async { [weak self] in
      guard let self, failure == nil else { return }
      do { try stream?.accept(copy) } catch { failure = error as? VoiceError ?? .audio }
    }
  }
  func finish(_ completion: @escaping (Result<VoiceCommand, VoiceError>) -> Void) {
    stop()
    Self.queue.async { [weak self] in
      guard let self else { return }
      let result: Result<VoiceCommand, VoiceError>
      do {
        if let failure { throw failure }
        guard let stream else { throw VoiceError.model }
        result = .success(try stream.finish())
      } catch { result = .failure(error as? VoiceError ?? .audio) }
      self.stream = nil
      DispatchQueue.main.async { completion(result) }
    }
  }
}
