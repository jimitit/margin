import AVFoundation
import Testing

@testable import Margin

@Test func missingMicrophoneFramesArentMistakenForSilence() async {
  let capture = VoiceCapture(.auto, models: testModels)
  let result = await withCheckedContinuation { continuation in
    capture.finish { continuation.resume(returning: $0) }
  }
  #expect(throws: VoiceError.audio) { _ = try result.get() }
  withExtendedLifetime(capture) {}
}

// Simulate a device query that doesn't return until after Space is released.
private final class StalledInput: VoiceInput {
  let resume = DispatchSemaphore(value: 0)
  let prepared = AsyncStream<Bool>.makeStream()
  let stopped = AsyncStream<Bool>.makeStream()
  func prepare(_ receive: @escaping (AVAudioPCMBuffer) -> Void) throws {
    prepared.continuation.yield(Thread.isMainThread)
    _ = resume.wait(timeout: .now() + 2)
  }
  func start() throws { Issue.record("Started a microphone after cancellation") }
  func stop() { stopped.continuation.yield(true) }
}

@MainActor @Test func cancelDuringMicrophoneSetupNeverStartsRecording() async {
  let m = Controller()
  let input = StalledInput()
  let capture = VoiceCapture(.auto, models: testModels)
  m.voice = capture
  m.voicePhase = .starting
  capture.record(input) { _ in Issue.record("Delivered a stale startup callback") }
  var prepared = input.prepared.stream.makeAsyncIterator()
  let ranOnMain = await prepared.next()
  #expect(ranOnMain == false)
  m.releaseVoice()
  #expect(m.voicePhase == .idle)
  #expect(m.voice == nil)
  input.resume.signal()
  var stopped = input.stopped.stream.makeAsyncIterator()
  #expect(await stopped.next() == true)
}

@Test(arguments: [16_000, 48_000])
func microphoneDeliversNativeRatePCM(rate: Int) throws {
  let format = try #require(AVAudioFormat(standardFormatWithSampleRate: Double(rate), channels: 1))
  let source = try #require(AVAudioPCMBuffer(pcmFormat: format, frameCapacity: 512))
  source.frameLength = 512
  source.floatChannelData![0].initialize(repeating: 0.125, count: 512)
  var timing = CMSampleTimingInfo(
    duration: CMTime(value: 1, timescale: Int32(rate)), presentationTimeStamp: .zero,
    decodeTimeStamp: .invalid)
  var sample: CMSampleBuffer?
  var size = MemoryLayout<Float>.size
  let result = CMSampleBufferCreate(
    allocator: nil, dataBuffer: nil, dataReady: false, makeDataReadyCallback: nil, refcon: nil,
    formatDescription: format.formatDescription, sampleCount: 512, sampleTimingEntryCount: 1,
    sampleTimingArray: &timing, sampleSizeEntryCount: 1, sampleSizeArray: &size,
    sampleBufferOut: &sample)
  try #require(result == noErr)
  let packet = try #require(sample)
  let attached = CMSampleBufferSetDataBufferFromAudioBufferList(
    packet, blockBufferAllocator: nil, blockBufferMemoryAllocator: nil, flags: 0,
    bufferList: source.audioBufferList)
  try #require(attached == noErr)
  let pcm = try #require(Microphone.pcm(packet))
  #expect(pcm.format.sampleRate == Double(rate))
  #expect(pcm.frameLength == 512)
  #expect(pcm.floatChannelData?[0][511] == 0.125)
}

private final class FixtureInput: VoiceInput {
  var send: ((AVAudioPCMBuffer) -> Void)?
  func prepare(_ receive: @escaping (AVAudioPCMBuffer) -> Void) throws { send = receive }
  func start() throws {
    let file = try AVAudioFile(
      forReading: URL(fileURLWithPath: #filePath)
        .deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
        .appendingPathComponent(".build/voice-fixtures/en.wav"))
    let pcm = try #require(
      AVAudioPCMBuffer(
        pcmFormat: file.processingFormat, frameCapacity: AVAudioFrameCount(file.length)))
    try file.read(into: pcm)
    send?(pcm)
  }
  func stop() { send = nil }
}

@MainActor @Test func microphoneReadyOnFirstBufferThenRecognizesSpeech() async throws {
  let capture = VoiceCapture(.auto, models: testModels)
  let ready = await withCheckedContinuation { continuation in
    capture.record(FixtureInput()) { success in
      #expect(Thread.isMainThread)
      continuation.resume(returning: success)
    }
  }
  try #require(ready)
  let result = await withCheckedContinuation { continuation in
    capture.finish { continuation.resume(returning: $0) }
  }
  #expect(try result.get().index == 3)
  withExtendedLifetime(capture) {}
}
