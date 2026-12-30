import AVFoundation
import Cocoa
import Testing

@testable import Margin

let testModels =
  ProcessInfo.processInfo.environment["MARGIN_TEST_MODELS"]
  .map { URL(fileURLWithPath: $0) } ?? ModelStore.directory

private let root = URL(fileURLWithPath: #filePath).deletingLastPathComponent()
  .deletingLastPathComponent().deletingLastPathComponent()

@Test func onlyExactSpokenPresetsReplaceTheInstruction() throws {
  for (text, index) in [
    ("  FIX  grammar! ", 0), ("व्याकरण ठीक करो।", 0), ("વ્યાકરણ સુધારો.", 0),
    ("Clean and crisp", 1), ("Client-ready", 2), ("Make it shorter.", 3),
    ("इसे छोटा करो", 3), ("આને ટૂંકું કરો", 3),
  ] {
    #expect(VoiceCommand(text)?.index == index)
  }
  for text in ["Fix grammar and translate", "Translate to Hindi!", "હિન્દીમાં અનુવાદ કરો."] {
    let command = try #require(VoiceCommand(text))
    #expect(command.index == 4)
    #expect(Edit("Sample", command.index, command.transcript).system.contains(text))
  }
  #expect(VoiceCommand("  … ") == nil)
}

@MainActor @Test func cancelDiscardsTranscriptAndDelayedRun() async throws {
  let controller = Controller()
  controller.page = .choose
  controller.presented = true
  controller.input = "Selection"
  controller.preset = 2
  controller.heard(try #require(VoiceCommand("Make it shorter.")))
  #expect(controller.voicePhase == .heard)
  let pending = controller.work
  controller.close()
  await pending?.value
  #expect(controller.voicePhase == .idle)
  #expect(controller.transcript.isEmpty)
  #expect(controller.preset == 2)
  #expect(controller.instruction.isEmpty)
}

@Test func missingSpeechPackFailsSafely() {
  #expect(throws: VoiceError.model) {
    _ = try SpeechStream(.hi, models: root.appendingPathComponent("missing"))
  }
}

@Test func silentGujaratiDoesNotRunAnEdit() throws {
  let stream = try SpeechStream(.gu, models: testModels)
  let format = try #require(AVAudioFormat(standardFormatWithSampleRate: 48000, channels: 2))
  let buffer = try #require(AVAudioPCMBuffer(pcmFormat: format, frameCapacity: 14400))
  buffer.frameLength = buffer.frameCapacity
  for i in 0..<2 { buffer.floatChannelData![i].initialize(repeating: 0, count: 14400) }
  try stream.accept(buffer)
  #expect(throws: VoiceError.silence) { _ = try stream.finish() }
}

@Test func voiceFixturesThroughCaptureAndTinyASR() async throws {
  try await verifySpeech(auto: false)
}

@Test func automaticSpeechLanguage() async throws {
  try await verifySpeech(auto: true)
}

private func verifySpeech(auto: Bool) async throws {
  for (language, expected, index) in [
    (VoiceLanguage.en, "make it shorter", 3), (.hi, "व्याकरण ठीक करो", 0),
    (.gu, "હિન્દીમાં અનુવાદ કરો", 4),
  ] {
    let capture = VoiceCapture(
      auto ? .auto : language, models: testModels)
    let file = try AVAudioFile(
      forReading: root.appendingPathComponent(
        ".build/voice-fixtures/\(language.rawValue).wav"))
    let buffer = try #require(
      AVAudioPCMBuffer(pcmFormat: file.processingFormat, frameCapacity: 1024))
    while file.framePosition < file.length {
      try file.read(into: buffer)
      capture.enqueue(buffer)
    }
    let result = await withCheckedContinuation { continuation in
      capture.finish { continuation.resume(returning: $0) }
    }
    let command = try result.get()
    #expect(
      command.transcript.lowercased().trimmingCharacters(in: .punctuationCharacters) == expected)
    #expect(command.index == index)
    withExtendedLifetime(capture) {}
  }
}

@Test func fillersAloneNeverDispatch() {
  for word in [
    "હા.", "હાં!", "हाँ।", "हां", "जी", "  YES… ", "yeah", "ok", "Okay!", "Uh", "Um", "Hmm.", "hmm",
  ] {
    #expect(VoiceCommand(word) == nil)
  }
  #expect(VoiceCommand("Okay, make it clearer")?.index == 4)
  #expect(VoiceCommand("Translate")?.index == 4)
}

@Test func roomNoiseCannotDispatch() throws {
  let format = try #require(AVAudioFormat(standardFormatWithSampleRate: 48000, channels: 1))
  let buffer = try #require(AVAudioPCMBuffer(pcmFormat: format, frameCapacity: 144000))
  buffer.frameLength = buffer.frameCapacity
  let models = testModels
  for db in [-50, -30, -14] {
    var seed: UInt64 = 9743
    // Uniform noise with the specified RMS, not peak amplitude.
    let amplitude = Float(pow(10, Double(db) / 20) * sqrt(3.0))
    for i in 0..<Int(buffer.frameLength) {
      seed = seed &* 6_364_136_223_846_793_005 &+ 1
      buffer.floatChannelData![0][i] = (Float(seed >> 40) / 8_388_608 - 1) * amplitude
    }
    for language in VoiceLanguage.allCases {
      let stream = try SpeechStream(language, models: models)
      try stream.accept(buffer)
      do {
        _ = try stream.finish()
        Issue.record("Noise produced a command in \(language) at \(db) dBFS")
      } catch VoiceError.silence {
        print("noise probe", language.rawValue, db, "dBFS 3s -> silence")
      }
    }
  }
}

@Test func meaningPromptDoesNotAskForAnEdit() throws {
  for request in [
    "What do you mean by these in English?", "What does this mean?",
    "આનો અંગ્રેજીમાં અર્થ શું થાય?", "इसका क्या मतलब है?",
  ] {
    let edit = Edit("Khanjvalvu", 4, request)
    #expect(edit.task == .meaning)
    #expect(edit.system.contains("phonetically"))
    #expect(!edit.system.contains("only edited text"))
    #expect(throws: Problem.noAnswer) { try edit.restore("Khanjvalvu.") }
    #expect(try edit.restore("To scratch.") == "To scratch.")
  }
  #expect(Edit("Text", 4, "Shorten without changing the meaning").task == .edit)
  #expect(Edit("Text", 4, "આને અંગ્રેજીમાં અનુવાદ કરો").task == .translation)
}

@Test func clickEndsOnlyAfterSpeechAndPause() throws {
  let file = try AVAudioFile(
    forReading: root.appendingPathComponent(".build/voice-fixtures/gu.wav"))
  let stream = try SpeechStream(.auto, models: testModels)
  let buffer = try #require(
    AVAudioPCMBuffer(pcmFormat: file.processingFormat, frameCapacity: 48000))
  try file.read(into: buffer)
  try stream.accept(buffer)
  #expect(try !stream.pausedAfterSpeech())
  buffer.frameLength = buffer.frameCapacity
  buffer.floatChannelData![0].initialize(repeating: 0, count: 48000)
  try stream.accept(buffer)
  #expect(try stream.pausedAfterSpeech())
  let command = try stream.finish()
  #expect(command.transcript.contains("અનુવાદ"))
}

@Test func autoIdentifiesMissingGujaratiWithoutDownloading() throws {
  let folder = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
  try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
  defer { try? FileManager.default.removeItem(at: folder) }
  for asset in VoiceAsset.shared {
    try FileManager.default.copyItem(
      at: testModels.appendingPathComponent(asset.rawValue),
      to: folder.appendingPathComponent(asset.rawValue))
  }
  let file = try AVAudioFile(
    forReading: root.appendingPathComponent(".build/voice-fixtures/gu.wav"))
  let buffer = try #require(
    AVAudioPCMBuffer(pcmFormat: file.processingFormat, frameCapacity: 48000))
  try file.read(into: buffer)
  let stream = try SpeechStream(.auto, models: folder)
  #expect(throws: VoiceError.needsPack(.gu)) {
    try stream.accept(buffer)
    _ = try stream.finish()
  }
  #expect(!ModelStore(folder: folder).contains(.gu))
}
