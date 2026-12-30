import Foundation
import Testing

@testable import Margin

// Each protocol runs only in the explicitly injected ephemeral session.
private class Blocked: URLProtocol {
  private static let lock = NSLock()
  private static var hits = 0
  static var requests: Int { lock.withLock { hits } }
  override class func canInit(with request: URLRequest) -> Bool { true }
  override class func canonicalRequest(for request: URLRequest) -> URLRequest { request }
  override func startLoading() {
    Self.lock.withLock { Self.hits += 1 }
    client?.urlProtocol(self, didFailWithError: URLError(.notConnectedToInternet))
  }
  override func stopLoading() {}
  func send(_ data: Data, status: Int = 200, finish: Bool = true) {
    let response = HTTPURLResponse(
      url: request.url!, statusCode: status, httpVersion: nil, headerFields: nil)!
    client?.urlProtocol(self, didReceive: response, cacheStoragePolicy: .notAllowed)
    client?.urlProtocol(self, didLoad: data)
    if finish { client?.urlProtocolDidFinishLoading(self) }
  }
}
private final class Valid: Blocked {
  override func startLoading() {
    send(try! Data(contentsOf: testModels.appendingPathComponent(request.url!.lastPathComponent)))
  }
}
private final class Invalid: Blocked {
  override func startLoading() { send(Data("damaged".utf8)) }
}
private final class Failed: Blocked {
  override func startLoading() { send(Data(), status: 503) }
}
private final class Slow: Blocked {
  override func startLoading() { send(Data(repeating: 0, count: 64_000), finish: false) }
}
private func stub(_ type: Blocked.Type, folder: URL? = nil) -> ModelStore {
  let config = URLSessionConfiguration.ephemeral
  config.protocolClasses = [type]
  return ModelStore(
    folder: folder
      ?? FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString),
    configuration: config)
}

@Suite(.serialized) struct PackTests {
  @Test func downloadAndVerify() async throws {
    let store = stub(Valid.self)
    defer { try? FileManager.default.removeItem(at: store.folder) }
    try await store.install(.vad)
    #expect(try VoiceAsset.vad.read(in: store.folder).count == 2_204_103)
    let file = store.folder.appendingPathComponent(VoiceAsset.vad.rawValue)
    try Data("corruption".utf8).write(to: file)
    #expect(throws: PackError.checksum) { _ = try VoiceAsset.vad.read(in: store.folder) }
    #expect(!store.contains(.vad))
  }

  @Test func cachedSecondUseWithNetworkBlocked() async throws {
    let store = stub(Blocked.self, folder: testModels)
    let before = Blocked.requests
    for asset in VoiceAsset.allCases { try await store.install(asset) }
    #expect(Blocked.requests == before)
    print("Blocked URLProtocol: five verified files, \(Blocked.requests - before) requests")
  }

  @Test func offlineFailureAndChecksumMismatch() async {
    for (type, expected) in [
      (Blocked.self, PackError.offline), (Failed.self, .download), (Invalid.self, .checksum),
    ] {
      let store = stub(type)
      await #expect(throws: expected) { try await store.install(.hi) }
      #expect(!FileManager.default.fileExists(atPath: store.folder.path))
    }
  }

  @Test func cancelMidTransfer() async {
    let store = stub(Slow.self)
    let (stream, signal) = AsyncStream<Double>.makeStream()
    let task = Task { try await store.install(.vad) { signal.yield($0) } }
    for await fraction in stream where fraction > 0 {
      task.cancel()
      break
    }
    await #expect(throws: CancellationError.self) { try await task.value }
    #expect(!store.contains(.vad))
  }

  @MainActor @Test func firstLaunchSelectionAndSkip() async {
    let m = Controller()
    m.store = stub(Slow.self)
    m.page = .packs
    m.packs = PackPlan(m.store)
    #expect(m.packs.setupFiles == [.vad, .lid, .en, .hi, .gu])
    m.download(m.packs.setupFiles)
    let pending = m.packTask
    m.selectPack(.gu, enabled: false)
    #expect(m.packs.setupFiles == [.vad, .lid, .en, .hi])
    m.selectPack(.en, enabled: false)
    m.selectPack(.hi, enabled: false)
    #expect(m.packs.setupFiles.isEmpty)
    #expect(m.packTask == nil)
    await pending?.value
    #expect(m.voice == nil)
    #expect(!m.store.contains(.vad))
  }

  @MainActor @Test func settingsRemoveAndAdd() async throws {
    let m = Controller()
    m.store = stub(Blocked.self)
    defer { try? FileManager.default.removeItem(at: m.store.folder) }
    try FileManager.default.createDirectory(at: m.store.folder, withIntermediateDirectories: true)
    for asset in [VoiceAsset.vad, .lid, .gu] {
      try FileManager.default.copyItem(
        at: testModels.appendingPathComponent(asset.rawValue),
        to: m.store.folder.appendingPathComponent(asset.rawValue))
    }
    m.page = .settings
    m.packs = PackPlan(m.store)
    m.manage(.gu)
    #expect(!m.store.contains(.gu))
    #expect(m.packs.installed == [.vad, .lid])
    #expect(throws: VoiceError.needsPack(.gu)) { _ = try SpeechStream(.gu, models: m.store.folder) }
    m.manage(.gu)
    await m.packTask?.value
    #expect(m.packs.message == PackError.offline.rawValue)
    #expect(m.packTask == nil)
    #expect(m.voicePhase == .idle)
    #expect(m.voice == nil)
  }
}
