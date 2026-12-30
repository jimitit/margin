import AVFoundation
import AudioToolbox
import CoreAudio

// Route only this engine. Never change the user's system input or output.
enum Microphone {
  static func builtIn() -> AudioDeviceID? {
    var list = AudioObjectPropertyAddress(
      mSelector: kAudioHardwarePropertyDevices,
      mScope: kAudioObjectPropertyScopeGlobal, mElement: kAudioObjectPropertyElementMain)
    let system = AudioObjectID(kAudioObjectSystemObject)
    var size: UInt32 = 0
    guard AudioObjectGetPropertyDataSize(system, &list, 0, nil, &size) == noErr, size > 0 else {
      return nil
    }
    var devices = [AudioDeviceID](
      repeating: 0, count: Int(size) / MemoryLayout<AudioDeviceID>.stride)
    guard AudioObjectGetPropertyData(system, &list, 0, nil, &size, &devices) == noErr else {
      return nil
    }
    return devices.first { device in
      var transport = AudioObjectPropertyAddress(
        mSelector: kAudioDevicePropertyTransportType,
        mScope: kAudioObjectPropertyScopeGlobal, mElement: kAudioObjectPropertyElementMain)
      var type: UInt32 = 0
      var bytes = UInt32(MemoryLayout.size(ofValue: type))
      guard AudioObjectGetPropertyData(device, &transport, 0, nil, &bytes, &type) == noErr,
        type == kAudioDeviceTransportTypeBuiltIn
      else { return false }
      var streams = AudioObjectPropertyAddress(
        mSelector: kAudioDevicePropertyStreams,
        mScope: kAudioObjectPropertyScopeInput, mElement: kAudioObjectPropertyElementMain)
      return AudioObjectGetPropertyDataSize(device, &streams, 0, nil, &bytes) == noErr && bytes > 0
    }
  }

  static func configure(_ node: AVAudioInputNode, preferBuiltIn: Bool) throws {
    if preferBuiltIn, var device = builtIn() {
      guard let unit = node.audioUnit else { throw VoiceError.audio }
      var current = AudioDeviceID(kAudioObjectUnknown)
      var size = UInt32(MemoryLayout<AudioDeviceID>.size)
      let status = AudioUnitGetProperty(
        unit, kAudioOutputUnitProperty_CurrentDevice,
        kAudioUnitScope_Global, 0, &current, &size)
      if status != noErr || current != device {
        guard
          AudioUnitSetProperty(
            unit, kAudioOutputUnitProperty_CurrentDevice,
            kAudioUnitScope_Global, 0, &device, UInt32(MemoryLayout<AudioDeviceID>.size)) == noErr
        else { throw VoiceError.audio }
      }
    }
    let hardware = node.inputFormat(forBus: 0)
    guard hardware.sampleRate > 0, hardware.channelCount > 0 else { throw VoiceError.audio }
  }
}
