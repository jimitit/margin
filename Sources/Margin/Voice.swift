import AVFoundation
import CTinyASR

enum VoiceLanguage: String, CaseIterable {
  case auto, en, hi, gu
  static let supported: [VoiceLanguage] = [.en, .hi, .gu]
  var name: String {
    switch self {
    case .auto: return "Auto"
    case .en: return "English"
    case .hi: return "हिन्दी"
    case .gu: return "ગુજરાતી"
    }
  }
  var asset: VoiceAsset? {
    switch self {
    case .auto: return nil
    case .en: return .en
    case .hi: return .hi
    case .gu: return .gu
    }
  }
}

struct VoiceCommand {
  let transcript: String
  let index: Int

  private static let fillers: Set<String> = [
    "yes", "yeah", "yep", "yup", "ok", "okay", "uh", "um", "umm", "uhh", "ah", "oh",
    "hmm", "hm", "hmmm", "huh", "no", "nope", "હા", "હાં", "હમ્મ", "હું", "ના", "ઓકે",
    "हाँ", "हां", "हा", "हूँ", "हम्म", "जी", "ओके", "नहीं",
  ]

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
    default:
      guard !Self.fillers.contains(phrase) else { return nil }
      index = 4
    }
  }
}

enum VoiceError: Error, Equatable {
  case model, audio, silence, checksum
  case needsPack(VoiceLanguage)
  var rawValue: String {
    switch self {
    case .model: return "Couldn’t load voice files. Check Language packs in Settings."
    case .audio: return "Check the microphone in Margin settings and try again."
    case .silence: return "No speech detected. Check your mic and try again."
    case .checksum: return PackError.checksum.rawValue
    case .needsPack(let language): return "Click or hold Space to download " + language.name + "."
    }
  }
}

private func verified(_ asset: VoiceAsset, in folder: URL, missing: VoiceError = .model) throws
  -> Data
{
  do { return try asset.read(in: folder) } catch PackError.checksum {
    throw VoiceError.checksum
  } catch { throw missing }
}

// Use Silero explicitly before accepting a transcript. The recognizer can emit
// plausible words even if its own end-of-turn detection never saw speech.
final class SpeechDetector {
  private let handle: OpaquePointer

  init(models: URL) throws {
    let data = try verified(.lid, in: models)
    let vad = try verified(.vad, in: models)
    guard
      let handle = data.withUnsafeBytes({
        tinylid_load($0.bindMemory(to: UInt8.self).baseAddress, $0.count)
      })
    else { throw VoiceError.model }
    let status = vad.withUnsafeBytes {
      tinylid_set_vad(handle, $0.bindMemory(to: UInt8.self).baseAddress, $0.count)
    }
    guard status == 0 else {
      tinylid_free(handle)
      throw VoiceError.model
    }
    tinylid_set_threads(handle, 4)
    self.handle = handle
  }
  deinit { tinylid_free(handle) }

  // Restrict identification to the three supported packs. Short Hindi and
  // Gujarati commands can be close, so keep a plausible alternate for presets.
  func languages(for speech: [Float]) throws -> [VoiceLanguage] {
    var probs = [Float](repeating: 0, count: Int(tinylid_num_languages(handle)))
    guard tinylid_predict_parallel(handle, speech, speech.count, 16000, 0, &probs) == 0 else {
      throw VoiceError.model
    }
    var scores: [(language: VoiceLanguage, score: Float)] = []
    for i in probs.indices {
      guard let name = tinylid_language(handle, UInt32(i)),
        let language = VoiceLanguage(rawValue: String(cString: name)), language != .auto
      else { continue }
      scores.append((language, probs[i]))
    }
    scores.sort { $0.score > $1.score }
    guard let first = scores.first, first.score > 0 else { throw VoiceError.silence }
    return scores.prefix(2).filter { $0.score >= first.score * 0.5 }.map(\.language)
  }

  func speech(in audio: [Float]) throws -> [Float] {
    guard !audio.isEmpty else { throw VoiceError.silence }
    var output = [Float](repeating: 0, count: audio.count)
    let count = tinylid_speech(handle, audio, audio.count, &output)
    guard count >= 0 else { throw VoiceError.model }
    guard count > 0 else { throw VoiceError.silence }
    output.removeLast(output.count - Int(count))
    return output
  }
}

private final class SpeechDecoder {
  private let model: OpaquePointer
  private let session: OpaquePointer
  private var words: [String] = []

  init(_ language: VoiceLanguage, models: URL) throws {
    guard let asset = language.asset else { throw VoiceError.model }
    let pack = try verified(asset, in: models, missing: .needsPack(language))
    let vad = try verified(.vad, in: models)
    let loaded = pack.withUnsafeBytes { bytes in
      vad.withUnsafeBytes { detector in
        tinyasr_load(
          bytes.bindMemory(to: UInt8.self).baseAddress, bytes.count,
          detector.bindMemory(to: UInt8.self).baseAddress, detector.count, nil, 0)
      }
    }
    guard let model = loaded else { throw VoiceError.model }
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

  func push(_ samples: UnsafePointer<Float>, _ count: Int) throws {
    try consume(tinyasr_session_push(session, samples, count))
  }

  func finish() throws -> VoiceCommand? {
    try consume(tinyasr_session_finish(session))
    return VoiceCommand(words.joined(separator: " "))
  }
}

// A single worker owns resampling, speech detection and recognition.
final class SpeechStream {
  private let models: URL
  private var decoder: SpeechDecoder?
  private let detector: SpeechDetector
  private let format = AVAudioFormat(standardFormatWithSampleRate: 16000, channels: 1)!
  private var converter: AVAudioConverter?
  private var audio: [Float] = []
  private var nextDetection = 32000
  private var nextPauseCheck = 8000
  private var heardSpeech = false

  init(_ language: VoiceLanguage, models: URL) throws {
    self.models = models
    detector = try SpeechDetector(models: models)
    if language != .auto { decoder = try SpeechDecoder(language, models: models) }
  }

  // Check a rolling window only in click mode. A pause ends this single utterance.
  func pausedAfterSpeech() throws -> Bool {
    guard audio.count >= nextPauseCheck else { return false }
    nextPauseCheck = audio.count + 4000
    do {
      _ = try detector.speech(in: Array(audio.suffix(24000)))
      heardSpeech = true
      return false
    } catch VoiceError.silence { return heardSpeech }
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
        audio.append(
          contentsOf: UnsafeBufferPointer(start: samples[0], count: Int(pcm.frameLength)))
        if let decoder {
          try decoder.push(samples[0], Int(pcm.frameLength))
        } else if audio.count >= nextDetection {
          nextDetection = audio.count + 16000
          if let speech = try? detector.speech(in: audio), speech.count >= 24000,
            let language = try detector.languages(for: speech).first
          {
            let stream = try SpeechDecoder(language, models: models)
            try stream.push(audio, audio.count)
            decoder = stream
          }
        }
      }
      if status != .haveData || pcm.frameLength == 0 { return }
    }
  }

  func finish() throws -> VoiceCommand {
    if let converter { try convert(nil, with: converter) }
    let speech = try detector.speech(in: audio)
    if let decoder {
      guard let result = try decoder.finish() else { throw VoiceError.silence }
      return result
    }
    let ranked = try detector.languages(for: speech)
    var first: VoiceCommand?
    for language in ranked {
      if first != nil, let asset = language.asset,
        !FileManager.default.fileExists(atPath: models.appendingPathComponent(asset.rawValue).path)
      {
        continue
      }
      let stream = try SpeechDecoder(language, models: models)
      try stream.push(audio, audio.count)
      guard let command = try stream.finish() else { continue }
      if command.index != 4 { return command }
      if first == nil { first = command }
    }
    guard let first else { throw VoiceError.silence }
    return first
  }
}

final class VoiceCapture {
  private static let queue = DispatchQueue(label: "in.jimit.Margin.speech", qos: .userInitiated)
  private var engine: AVAudioEngine?
  // Accessed only on queue. Weak queue captures drop pending audio on cancellation.
  private var stream: SpeechStream?
  private var failure: VoiceError?
  private var onPause: ((VoiceCapture) -> Void)?

  init(_ language: VoiceLanguage, models: URL, onPause: ((VoiceCapture) -> Void)? = nil) {
    self.onPause = onPause
    Self.queue.async { [weak self] in
      do {
        let stream = try SpeechStream(language, models: models)
        self?.stream = stream
      } catch { self?.failure = error as? VoiceError ?? .model }
    }
  }

  func record(preferBuiltIn: Bool) throws {
    let engine = AVAudioEngine()
    let input = engine.inputNode
    try Microphone.configure(input, preferBuiltIn: preferBuiltIn)
    let format = input.inputFormat(forBus: 0)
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
      do {
        try stream?.accept(copy)
        if let onPause, try stream?.pausedAfterSpeech() == true {
          self.onPause = nil
          DispatchQueue.main.async { onPause(self) }
        }
      } catch { failure = error as? VoiceError ?? .audio }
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
