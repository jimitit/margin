import Carbon
import Cocoa

struct Guardrail {
  static let excluded =
    "terminal, iterm, warp, alacritty, kitty, ghostty, xcode, vscode, codeoss, jetbrains, cursor, zed, sublime, android.studio"
  static func skip(_ id: String, secure: Bool, automatic: Bool, block: String = excluded) -> Bool {
    let app = id.lowercased()
    if secure || id.isEmpty
      || [
        "password", "bitwarden", "keepass", "keychain", "dashlane", "enpass", "strongbox",
        "keepersecurity", "protonpass", "lastpass", "nordpass",
      ].contains(where: app.contains)
    {
      return true
    }
    return automatic
      && block.lowercased().split(separator: ",").map { $0.trimmingCharacters(in: .whitespaces) }
        .contains { !$0.isEmpty && app.contains($0) }
  }
}
struct Focus {
  let element: AXUIElement, text: String, range: CFRange, pid: pid_t
  static func attr(_ element: AXUIElement, _ name: String) -> CFTypeRef? {
    var value: CFTypeRef?
    guard AXUIElementCopyAttributeValue(element, name as CFString, &value) == .success else {
      return nil
    }
    return value
  }
  static func protected(_ field: AXUIElement) -> Bool {
    let role = attr(field, kAXSubroleAttribute) as? String ?? ""
    return role.lowercased().contains("secure")
      || (attr(field, "AXProtectedContent") as? Bool) == true
  }
  static var secure: Bool {
    guard AXIsProcessTrusted(), let host = NSWorkspace.shared.frontmostApplication else {
      return false
    }
    let app = AXUIElementCreateApplication(host.processIdentifier)
    AXUIElementSetMessagingTimeout(app, 0.25)
    guard let obj = attr(app, kAXFocusedUIElementAttribute),
      CFGetTypeID(obj) == AXUIElementGetTypeID()
    else { return false }
    return protected(obj as! AXUIElement)
  }
  static func current() -> Focus? {
    guard AXIsProcessTrusted(), !IsSecureEventInputEnabled(),
      let host = NSWorkspace.shared.frontmostApplication,
      !Guardrail.skip(host.bundleIdentifier ?? "", secure: false, automatic: false)
    else { return nil }
    let app = AXUIElementCreateApplication(host.processIdentifier)
    AXUIElementSetMessagingTimeout(app, 0.25)
    guard let obj = attr(app, kAXFocusedUIElementAttribute),
      CFGetTypeID(obj) == AXUIElementGetTypeID()
    else { return nil }
    let field = obj as! AXUIElement
    AXUIElementSetMessagingTimeout(field, 0.25)
    guard !protected(field),
      let text = attr(field, kAXSelectedTextAttribute) as? String,
      let value = attr(field, kAXSelectedTextRangeAttribute),
      CFGetTypeID(value) == AXValueGetTypeID()
    else { return nil }
    var range = CFRange()
    guard AXValueGetValue(value as! AXValue, .cfRange, &range), range.length > 0 else { return nil }
    return Focus(element: field, text: text, range: range, pid: host.processIdentifier)
  }
  func valid() -> Bool {
    guard let other = Self.current() else { return false }
    return pid == other.pid && CFEqual(element, other.element)
      && range.location == other.range.location && range.length == other.range.length
      && text == other.text
  }
}

class Shortcut {
  var ref: EventHotKeyRef?
  static let choices = ["⇧⌘R", "⌥⌘R", "⇧⌘E", "⌃⌥R", "Off"]
  init(_ action: @escaping () -> Void) {
    self.action = action
    var type = EventTypeSpec(
      eventClass: OSType(kEventClassKeyboard), eventKind: UInt32(kEventHotKeyPressed))
    InstallEventHandler(
      GetApplicationEventTarget(),
      { _, _, ptr in
        guard let ptr else { return OSStatus(eventNotHandledErr) }
        Unmanaged<Shortcut>.fromOpaque(ptr).takeUnretainedValue().action()
        return noErr
      }, 1, &type, Unmanaged.passUnretained(self).toOpaque(), nil)
  }
  let action: () -> Void
  func bind(_ i: Int) -> Bool {
    if let ref {
      UnregisterEventHotKey(ref)
      self.ref = nil
    }
    if i == 4 { return true }
    let flags = [shiftKey | cmdKey, optionKey | cmdKey, shiftKey | cmdKey, controlKey | optionKey]
    return RegisterEventHotKey(
      UInt32(i == 2 ? kVK_ANSI_E : kVK_ANSI_R), UInt32(flags[i]),
      EventHotKeyID(signature: 0x4D52_474E, id: 1), GetApplicationEventTarget(), 0, &ref) == noErr
  }
}

enum Vault {
  static func query(_ router: Bool) -> [String: Any] {
    [
      kSecClass as String: kSecClassGenericPassword, kSecAttrService as String: "in.jimit.Margin",
      kSecAttrAccount as String: router ? "OpenRouter" : "Anthropic",
    ]
  }
  static func read(_ router: Bool) -> String? {
    var q = query(router)
    q[kSecReturnData as String] = true
    var result: CFTypeRef?
    guard SecItemCopyMatching(q as CFDictionary, &result) == errSecSuccess,
      let data = result as? Data
    else { return nil }
    return String(data: data, encoding: .utf8)
  }
  static func save(_ key: String, _ router: Bool) -> Bool {
    let q = query(router)
    let value = [kSecValueData as String: Data(key.utf8)]
    let status = SecItemUpdate(q as CFDictionary, value as CFDictionary)
    if status == errSecItemNotFound {
      return SecItemAdd(q.merging(value) { $1 } as CFDictionary, nil) == errSecSuccess
    }
    return status == errSecSuccess
  }
}
