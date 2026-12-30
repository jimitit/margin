import CryptoKit
import Foundation
import zlib

enum VoiceAsset: String, CaseIterable {
  case vad = "silero_vad.onnx"
  case lid = "tinylid.bin"
  case en = "en-ru-uk.tzf"
  case hi = "hi-mr-ur.tzf"
  case gu = "gu-bn-pa-si-or-as.tzf"

  static let shared: [VoiceAsset] = [.vad, .lid]

  var source: URL {
    if self == .vad {
      return URL(
        string:
          "https://raw.githubusercontent.com/snakers4/silero-vad/57053ec6ef95ab4704d380e3ff5b98c2f093586c/src/silero_vad/data/silero_vad.onnx"
      )!
    }
    return URL(
      string:
        "https://huggingface.co/TelegramMessenger/TinyASR/resolve/0b8ad96c026b90e3d47e20fa2b3d7b0c87a68239/models/\(rawValue).gz"
    )!
  }
  var title: String {
    switch self {
    case .vad: return "Speech detection"
    case .lid: return "Language detection"
    default: return VoiceLanguage.supported.first { $0.asset == self }!.name
    }
  }
  var bytes: Int64 {
    switch self {
    case .vad: return 2_204_103
    case .lid: return 3_877_996
    case .en: return 33_400_935
    case .hi: return 31_845_582
    case .gu: return 38_290_793
    }
  }

  private static let pins: [String: String] = {
    var manifest = Bundle.main.url(forResource: "Models", withExtension: "sha256")
    #if DEBUG
      if manifest == nil {
        manifest = URL(fileURLWithPath: #filePath).deletingLastPathComponent()
          .deletingLastPathComponent().deletingLastPathComponent().appendingPathComponent(
            "Models.sha256")
      }
    #endif
    guard let manifest, let text = try? String(contentsOf: manifest, encoding: .utf8) else {
      return [:]
    }
    var result = [String: String]()
    for line in text.split(separator: "\n") {
      let pair = line.split(separator: " ")
      guard pair.count == 2 else { return [:] }
      result[String(pair[1])] = String(pair[0])
    }
    return result
  }()

  func verify(_ data: Data) throws {
    let hash = SHA256.hash(data: data).map { String(format: "%02x", $0) }.joined()
    guard hash == Self.pins["Models/" + rawValue] else { throw PackError.checksum }
  }

  // Pass precisely the bytes that were verified to the C decoder.
  func read(in folder: URL) throws -> Data {
    let file = folder.appendingPathComponent(rawValue)
    let data = try Data(contentsOf: file)
    do { try verify(data) } catch {
      try? FileManager.default.removeItem(at: file)
      throw error
    }
    return data
  }
}

enum PackError: String, Error {
  case offline = "You’re offline. Reconnect and try again."
  case download = "Download failed. Check your connection and try again."
  case checksum = "Voice file failed its checksum. Please download it again."
  case storage = "Couldn’t save voice files. Check available space and try again."
}

private final class Transfer: NSObject, URLSessionDataDelegate, @unchecked Sendable {
  let asset: VoiceAsset
  let update: @Sendable (Double) -> Void
  init(_ asset: VoiceAsset, _ update: @escaping @Sendable (Double) -> Void) {
    self.asset = asset
    self.update = update
  }
  func urlSession(
    _ session: URLSession, task: URLSessionTask,
    willPerformHTTPRedirection response: HTTPURLResponse, newRequest request: URLRequest,
    completionHandler: @escaping (URLRequest?) -> Void
  ) {
    let host = request.url?.host?.lowercased() ?? ""
    let allowed =
      asset != .vad && request.url?.scheme == "https"
      && (host == "huggingface.co" || host.hasSuffix(".huggingface.co") || host.hasSuffix(".hf.co"))
    completionHandler(allowed ? request : nil)
  }
  // The session's serial delegate queue owns the transfer until completion.
  private var sink: FileHandle?
  private var completion: CheckedContinuation<Void, Error>?
  private var received: Int64 = 0
  private var percent = 0
  private var failure: PackError?

  func fetch(to file: URL, configuration: URLSessionConfiguration) async throws {
    guard FileManager.default.createFile(atPath: file.path, contents: nil),
      let handle = try? FileHandle(forWritingTo: file)
    else { throw PackError.storage }
    sink = handle
    let queue = OperationQueue()
    queue.maxConcurrentOperationCount = 1
    queue.isSuspended = true
    let session = URLSession(configuration: configuration, delegate: self, delegateQueue: queue)
    let task = session.dataTask(with: asset.source)
    defer { session.finishTasksAndInvalidate() }
    try await withTaskCancellationHandler {
      try await withCheckedThrowingContinuation { continuation in
        completion = continuation
        task.resume()
        queue.isSuspended = false
      }
    } onCancel: {
      task.cancel()
    }
  }

  func urlSession(_ session: URLSession, dataTask: URLSessionDataTask, didReceive data: Data) {
    received += Int64(data.count)
    guard received <= asset.bytes else {
      failure = .checksum
      dataTask.cancel()
      return
    }
    do { try sink?.write(contentsOf: data) } catch {
      failure = .storage
      dataTask.cancel()
      return
    }
    let now = Int(received * 100 / asset.bytes)
    if now > percent {
      percent = now
      update(Double(now) / 100)
    }
  }

  func urlSession(_ session: URLSession, task: URLSessionTask, didCompleteWithError error: Error?) {
    do {
      try sink?.close()
      if let failure { throw failure }
      if let error { throw error }
      guard (task.response as? HTTPURLResponse)?.statusCode == 200 else { throw PackError.download }
      completion?.resume()
    } catch { completion?.resume(throwing: error) }
    completion = nil
  }
}

struct ModelStore {
  static let directory = FileManager.default.urls(
    for: .applicationSupportDirectory, in: .userDomainMask)[0]
    .appendingPathComponent("Margin/models", isDirectory: true)
  let folder: URL
  let configuration: URLSessionConfiguration

  init(folder: URL = Self.directory, configuration: URLSessionConfiguration = .ephemeral) {
    self.folder = folder
    configuration.urlCache = nil
    configuration.httpCookieStorage = nil
    configuration.urlCredentialStorage = nil
    configuration.timeoutIntervalForRequest = 30
    self.configuration = configuration
  }
  func contains(_ asset: VoiceAsset) -> Bool {
    FileManager.default.fileExists(atPath: folder.appendingPathComponent(asset.rawValue).path)
  }
  func remove(_ asset: VoiceAsset) throws {
    if contains(asset) {
      try FileManager.default.removeItem(at: folder.appendingPathComponent(asset.rawValue))
    }
  }

  func install(_ asset: VoiceAsset, progress: @escaping @Sendable (Double) -> Void = { _ in })
    async throws
  {
    try Task.checkCancellation()
    if contains(asset) {
      do {
        _ = try asset.read(in: folder)
        return
      } catch let error as PackError { throw error } catch { throw PackError.storage }
    }
    let file = FileManager.default.temporaryDirectory.appendingPathComponent(
      UUID().uuidString + ".partial")
    defer { try? FileManager.default.removeItem(at: file) }
    do {
      try await Transfer(asset, progress).fetch(to: file, configuration: configuration)
    } catch {
      try Task.checkCancellation()
      if let failure = error as? PackError { throw failure }
      if Problem.network(error) == .offline { throw PackError.offline }
      throw PackError.download
    }
    try Task.checkCancellation()
    let data = try unpack(file)
    try asset.verify(data)
    try Task.checkCancellation()
    do {
      try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
      try data.write(to: folder.appendingPathComponent(asset.rawValue), options: .atomic)
    } catch { throw PackError.storage }
  }

  // zlib also passes through uncompressed files (Silero). Bound the expansion
  // before hashing, and never expose a partial model to the speech worker.
  private func unpack(_ file: URL) throws -> Data {
    guard let stream = gzopen(file.path, "rb") else { throw PackError.download }
    defer { gzclose(stream) }
    var data = Data()
    var buffer = [UInt8](repeating: 0, count: 131072)
    while true {
      try Task.checkCancellation()
      let count = gzread(stream, &buffer, UInt32(buffer.count))
      guard count >= 0, data.count + Int(count) <= 45_000_000 else { throw PackError.checksum }
      if count == 0 { return data }
      data.append(buffer, count: Int(count))
    }
  }
}
