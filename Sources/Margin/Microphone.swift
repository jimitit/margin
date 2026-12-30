import AVFoundation
import CoreAudio

protocol VoiceInput: AnyObject {
  func prepare(_ receive: @escaping (AVAudioPCMBuffer) -> Void) throws
  func start() throws
  func stop()
}

// Choose the source before constructing the capture graph. Retargeting an
// AVAudioEngine I/O unit can race its Bluetooth device change listener and
// leave inputFormat(forBus:) waiting indefinitely for the hardware format.
final class Microphone: NSObject, VoiceInput, AVCaptureAudioDataOutputSampleBufferDelegate {
  private let preferBuiltIn: Bool
  private var session: AVCaptureSession?
  private var receive: ((AVAudioPCMBuffer) -> Void)?
  private static let buffers = DispatchQueue(label: "in.jimit.Margin.buffers")

  init(preferBuiltIn: Bool) { self.preferBuiltIn = preferBuiltIn }

  static func device(preferBuiltIn: Bool) -> AVCaptureDevice? {
    if preferBuiltIn {
      let devices = AVCaptureDevice.DiscoverySession(
        deviceTypes: [.microphone], mediaType: .audio, position: .unspecified
      ).devices
      if let builtIn = devices.first(where: {
        $0.isConnected && $0.transportType == Int32(kAudioDeviceTransportTypeBuiltIn)
      }) {
        return builtIn
      }
    }
    return AVCaptureDevice.default(for: .audio)
  }

  func prepare(_ receive: @escaping (AVAudioPCMBuffer) -> Void) throws {
    guard let device = Self.device(preferBuiltIn: preferBuiltIn) else { throw VoiceError.audio }
    let input = try AVCaptureDeviceInput(device: device)
    let session = AVCaptureSession()
    guard session.canAddInput(input) else { throw VoiceError.audio }
    session.addInput(input)
    let output = AVCaptureAudioDataOutput()
    guard session.canAddOutput(output) else { throw VoiceError.audio }
    self.receive = receive
    output.setSampleBufferDelegate(self, queue: Self.buffers)
    session.addOutput(output)
    self.session = session
  }

  func start() throws {
    guard let session else { throw VoiceError.audio }
    session.startRunning()
    guard session.isRunning else { throw VoiceError.audio }
  }

  func stop() {
    session?.stopRunning()
    session = nil
  }

  static func pcm(_ sample: CMSampleBuffer) -> AVAudioPCMBuffer? {
    guard let description = sample.formatDescription,
      CMFormatDescriptionGetMediaSubType(description) == kAudioFormatLinearPCM
    else { return nil }
    let format = AVAudioFormat(cmAudioFormatDescription: description)
    guard format.sampleRate > 0, format.channelCount > 0, sample.numSamples > 0,
      let buffer = AVAudioPCMBuffer(
        pcmFormat: format, frameCapacity: AVAudioFrameCount(sample.numSamples))
    else { return nil }
    buffer.frameLength = buffer.frameCapacity
    guard
      CMSampleBufferCopyPCMDataIntoAudioBufferList(
        sample, at: 0,
        frameCount: Int32(sample.numSamples), into: buffer.mutableAudioBufferList) == noErr
    else { return nil }
    return buffer
  }

  func captureOutput(
    _ output: AVCaptureOutput, didOutput sampleBuffer: CMSampleBuffer,
    from connection: AVCaptureConnection
  ) {
    if let buffer = Self.pcm(sampleBuffer) { receive?(buffer) }
  }
}
