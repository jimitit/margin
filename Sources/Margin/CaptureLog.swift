import Cocoa

/// Capture metadata only. Never accept document strings, titles, URLs or arbitrary error details.
enum CaptureLog {
  static let limit = 32 * 1024
  enum Stage: String {
    case launch, shortcut, ax, copy, menu, result, empty, snapshotUnavailable, focusChanged
  }
  static func types(_ raw: [String]) -> String {
    let known: Set<String> = [
      "public.utf8-plain-text", "public.utf16-plain-text", "public.utf16-external-plain-text",
      "NSStringPboardType", "public.html", "text/html", "text/plain", "public.rtf",
      "public.rtfd", "public.png", "public.tiff", "public.url", "public.file-url",
      "org.chromium.internal.source-rfh-token", "org.chromium.web-custom-data",
      "org.chromium.source-url", "com.apple.webarchive", "com.apple.flat-rtfd",
      "Apple HTML pasteboard type", "NeXT Rich Text Format v1.0 pasteboard type",
    ]
    var names = raw.prefix(32).filter { known.contains($0) }
    if names.count < raw.count { names.append("other") }
    return names.joined(separator: ",")
  }

  static func bounded(_ previous: Data, adding line: Data) -> Data {
    var data = previous + line
    if data.count > limit {
      let tail = data.suffix(limit / 2)
      data = Data(tail.drop(while: { $0 != 10 }).dropFirst())
    }
    return data
  }

  static func record(
    _ stage: Stage, role: String? = nil, length: Int? = nil,
    board: NSPasteboard? = nil, menu: Bool? = nil
  ) {
    let id = NSWorkspace.shared.frontmostApplication?.bundleIdentifier ?? ""
    let bundle =
      id.range(of: #"^[a-zA-Z0-9_.-]{1,160}$"#, options: .regularExpression) != nil ? id : "unknown"
    var fields = [
      ISO8601DateFormatter().string(from: Date()), stage.rawValue, "front=\(bundle)",
      "trusted=\(AXIsProcessTrusted())",
    ]
    if let role, role.range(of: #"^AX[A-Za-z]{1,48}$"#, options: .regularExpression) != nil {
      fields.append("role=\(role)")
    }
    if let length { fields.append("axLength=\(length)") }
    if let menu { fields.append("menuCopy=\(menu)") }
    if let board {
      fields.append("changeCount=\(board.changeCount)")
      fields.append("types=\(types((board.types ?? []).map(\.rawValue)))")
    }
    let dir = FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent(
      "Library/Logs/Margin", isDirectory: true)
    let file = dir.appendingPathComponent("capture.log")
    do {
      try FileManager.default.createDirectory(
        at: dir, withIntermediateDirectories: true, attributes: [.posixPermissions: 0o700])
      let line = Data((fields.joined(separator: " ") + "\n").utf8)
      let old = (try? Data(contentsOf: file)) ?? Data()
      try bounded(old, adding: line).write(to: file, options: .atomic)
      try FileManager.default.setAttributes([.posixPermissions: 0o600], ofItemAtPath: file.path)
    } catch { /* Capture must remain usable when logging is unavailable. */  }
  }
}
