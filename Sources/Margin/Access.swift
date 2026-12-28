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
struct Selection {
  let text: String
  let range: CFRange?

  init?(_ text: String?, range: CFRange?) {
    guard let text, !text.isEmpty else { return nil }
    self.text = text
    self.range = range.flatMap { $0.location >= 0 && $0.length > 0 ? $0 : nil }
  }

  func matches(_ current: Selection?, sameField: Bool) -> Bool {
    guard let range else {
      // Chromium may expose only the text, or no selection attributes at all.
      return current == nil || current?.text == text
    }
    guard sameField, let current, let other = current.range else { return false }
    return text == current.text && range.location == other.location && range.length == other.length
  }
}

enum SelectionSource {
  case service, accessibility, commandCopy

  func editable(trusted: Bool, role: String?, settable: Bool?, explicit: Bool?) -> Bool {
    guard trusted else { return false }
    if explicit == false || role == "AXStaticText" { return false }
    if explicit == true || settable == true { return true }
    if let role, ["AXTextField", "AXTextArea", "AXComboBox"].contains(role) { return true }
    // Only a deliberate hotkey Copy can stand in for a missing AX element.
    return self == .commandCopy && role == nil && settable == nil
  }
}

enum ResultAction {
  case replaceNow, review, copy
  static func decide(editable: Bool, preset: Int) -> Self {
    guard editable else { return .copy }
    return preset == 0 ? .replaceNow : .review
  }
}

struct Focus {
  let host: NSRunningApplication
  let element: AXUIElement?
  let selection: Selection
  let editable: Bool
  let source: SelectionSource
  var text: String { selection.text }
  var pid: pid_t { host.processIdentifier }
  private static var hinted = Set<pid_t>()

  static func accepts(pid: pid_t, front: pid_t?, terminated: Bool, secure: Bool) -> Bool {
    pid > 0 && pid == front && !terminated && !secure
  }

  static func eligible(_ host: NSRunningApplication) -> Bool {
    AXIsProcessTrusted()
      && !Guardrail.skip(host.bundleIdentifier ?? "", secure: false, automatic: false)
      && accepts(
        pid: host.processIdentifier,
        front: NSWorkspace.shared.frontmostApplication?.processIdentifier,
        terminated: host.isTerminated, secure: IsSecureEventInputEnabled())
  }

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
    guard let host = NSWorkspace.shared.frontmostApplication else { return nil }
    return inspect(host, source: .accessibility)
  }

  static func inspect(
    _ host: NSRunningApplication, source: SelectionSource, supplied: Selection? = nil
  ) -> Focus? {
    func withoutField(trusted: Bool) -> Focus? {
      supplied.map {
        Focus(
          host: host, element: nil, selection: $0,
          editable: source.editable(trusted: trusted, role: nil, settable: nil, explicit: nil),
          source: source)
      }
    }
    guard eligible(host) else { return withoutField(trusted: false) }
    let app = AXUIElementCreateApplication(host.processIdentifier)
    AXUIElementSetMessagingTimeout(app, 0.25)
    func read() -> (field: AXUIElement?, text: String?, secure: Bool) {
      guard let obj = attr(app, kAXFocusedUIElementAttribute),
        CFGetTypeID(obj) == AXUIElementGetTypeID()
      else { return (nil, nil, false) }
      let field = obj as! AXUIElement
      AXUIElementSetMessagingTimeout(field, 0.25)
      guard !protected(field) else { return (nil, nil, true) }
      return (field, attr(field, kAXSelectedTextAttribute) as? String, false)
    }
    var result = read()
    if result.text?.isEmpty != false, !result.secure, hinted.insert(host.processIdentifier).inserted
    {
      for hint in ["AXManualAccessibility", "AXEnhancedUserInterface"] {
        AXUIElementSetAttributeValue(app, hint as CFString, kCFBooleanTrue)
        result = read()
        if result.text?.isEmpty == false || result.secure { break }
      }
    }
    guard !result.secure, eligible(host) else { return nil }
    guard let field = result.field else { return withoutField(trusted: true) }
    let role = attr(field, kAXRoleAttribute) as? String
    var flag = DarwinBoolean(false)
    let status = AXUIElementIsAttributeSettable(field, kAXValueAttribute as CFString, &flag)
    let writable = source.editable(
      trusted: true, role: role,
      settable: status == .success ? flag.boolValue : nil,
      explicit: attr(field, "AXEditable") as? Bool)
    let text = result.text.flatMap { $0.isEmpty ? nil : $0 }
    let matches = supplied == nil || text == nil || supplied?.text == text
    var range = CFRange()
    if let value = attr(field, kAXSelectedTextRangeAttribute),
      CFGetTypeID(value) == AXValueGetTypeID(), AXValueGetType(value as! AXValue) == .cfRange
    {
      _ = AXValueGetValue(value as! AXValue, .cfRange, &range)
    }
    guard let selection = Selection(supplied?.text ?? text, range: text == nil ? nil : range) else {
      return nil
    }
    return Focus(
      host: host, element: field, selection: selection, editable: writable && matches,
      source: source)
  }

  func valid(requireSelection: Bool = false) -> Bool {
    guard Self.eligible(host) else { return false }
    let current = Self.inspect(
      host, source: source, supplied: requireSelection || selection.range != nil ? nil : selection)
    guard let current, requireSelection || (editable && current.editable) else { return false }
    guard !Self.secure, Self.eligible(host) else { return false }
    let sameField =
      element.map { field in current.element.map { CFEqual(field, $0) } ?? false } ?? false
    return selection.matches(current.selection, sameField: sameField)
  }
}

/// A private source prevents the shortcut's Shift or Option flag leaking into Copy/Paste.
struct CommandKey {
  let down: CGEvent, up: CGEvent
  init?(_ key: Int) {
    guard let source = CGEventSource(stateID: .privateState),
      let down = CGEvent(keyboardEventSource: source, virtualKey: CGKeyCode(key), keyDown: true),
      let up = CGEvent(keyboardEventSource: source, virtualKey: CGKeyCode(key), keyDown: false)
    else { return nil }
    down.flags = .maskCommand
    up.flags = .maskCommand
    self.down = down
    self.up = up
  }
  func send(to pid: pid_t) {
    down.postToPid(pid)
    up.postToPid(pid)
  }
}

class Shortcut {
  var ref: EventHotKeyRef?
  static let bindings: [(label: String, key: Int?, modifiers: Int)] = [
    ("⌃⌥R", kVK_ANSI_R, controlKey | optionKey),
    ("⌥⌘R", kVK_ANSI_R, optionKey | cmdKey),
    ("⌃⌥M", kVK_ANSI_M, controlKey | optionKey),
    ("⇧⌘E", kVK_ANSI_E, shiftKey | cmdKey),
    ("Off", nil, 0),
  ]
  static let choices = bindings.map(\.label)
  static let defaultIndex = 0

  static func restoredIndex(_ stored: Int?, legacy: Bool) -> Int {
    guard let stored, choices.indices.contains(stored) else { return defaultIndex }
    // Old indices 0 and 3 converge on Control-Option-R. Shift-Command-E moved to 3.
    return legacy ? [0, 1, 3, 0, 4][stored] : stored
  }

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
    guard Self.bindings.indices.contains(i) else { return false }
    let binding = Self.bindings[i]
    guard let key = binding.key else { return true }
    return RegisterEventHotKey(
      UInt32(key), UInt32(binding.modifiers),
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
