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

  // Docs can expose a whitespace sentinel in its hidden text area for a real canvas selection.
  // Treat that as missing AX text, without stripping indentation or emoji joiners from real text.
  static func usable(_ text: String?) -> String? {
    guard let text,
      text.unicodeScalars.contains(where: {
        !$0.properties.isWhitespace && $0.properties.generalCategory != .format
      })
    else { return nil }
    return text
  }

  // Docs' hidden text area can omit LF separators that are present in the clipboard.
  // Permit only those omissions at capture. Validation later compares the exact AX snapshot.
  static func docsCopyMatches(_ copied: String, observed: String) -> Bool {
    var remaining = observed.utf8[...]
    for byte in copied.utf8 {
      if remaining.first == byte {
        remaining = remaining.dropFirst()
      } else if byte != 10 {
        return false
      }
    }
    return remaining.isEmpty
  }

  init?(_ text: String?, range: CFRange?) {
    guard let text = Self.usable(text) else { return nil }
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

  func editable(
    trusted: Bool, role: String?, settable: Bool?, explicit: Bool?,
    canvasPaste: @autoclosure () -> Bool = false
  ) -> Bool {
    guard trusted else { return false }
    if explicit == false || role == "AXStaticText" { return false }
    if explicit == true || settable == true { return true }
    if let role, ["AXTextField", "AXTextArea", "AXComboBox"].contains(role) { return true }
    // Docs' canvas can be a non-settable web area even when Edit > Paste is enabled.
    if self == .commandCopy, let role,
      ["AXWebArea", "AXGroup", "AXCanvas", "AXDocument"].contains(role),
      canvasPaste()
    {
      return true
    }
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

/// Keep a browser tab/window change from redirecting a delayed Copy or Paste.
struct SourceWindow {
  let pid: pid_t
  let window: AXUIElement?
  let document: String?

  init(_ host: NSRunningApplication) {
    pid = host.processIdentifier
    let app = AXUIElementCreateApplication(host.processIdentifier)
    AXUIElementSetMessagingTimeout(app, 0.2)
    guard let value = Focus.attr(app, kAXFocusedWindowAttribute),
      CFGetTypeID(value) == AXUIElementGetTypeID()
    else {
      window = nil
      document = nil
      return
    }
    let element = value as! AXUIElement
    AXUIElementSetMessagingTimeout(element, 0.2)
    window = element
    let documentValue = Focus.attr(element, kAXDocumentAttribute)
    document = (documentValue as? URL)?.absoluteString ?? documentValue as? String
  }

  func active(in host: NSRunningApplication) -> Bool {
    guard pid == host.processIdentifier, Focus.eligible(host), !Focus.secure else { return false }
    guard let window else { return true }
    let current = SourceWindow(host)
    guard let other = current.window, CFEqual(window, other) else { return false }
    return document == nil || document == current.document
  }

  static func isDocsEditor(_ document: String?) -> Bool {
    guard let document, let url = URL(string: document), url.scheme == "https",
      url.host == "docs.google.com"
    else { return false }
    let path = url.pathComponents
    return path.dropFirst().first == "document" && path.contains("d") && path.last == "edit"
  }

  // Some browsers publish AXURL on the focused web area instead of AXDocument on the window.
  func docsEditor(containing field: AXUIElement) -> Bool {
    if let document, !document.isEmpty { return Self.isDocsEditor(document) }
    var node = field
    for _ in 0..<8 {
      let role = Focus.attr(node, kAXRoleAttribute) as? String
      if role == "AXWebArea" {
        let url = Focus.attr(node, kAXURLAttribute)
        return Self.isDocsEditor((url as? URL)?.absoluteString ?? url as? String)
      }
      guard role != kAXWindowRole, let parent = Focus.attr(node, kAXParentAttribute),
        CFGetTypeID(parent) == AXUIElementGetTypeID()
      else { break }
      node = parent as! AXUIElement
    }
    return false
  }

  /// Look only in the source application's native Edit menu, never in page content.
  func editItem(_ title: String) -> AXUIElement? {
    func children(_ element: AXUIElement) -> [AXUIElement] {
      Focus.attr(element, kAXChildrenAttribute) as? [AXUIElement] ?? []
    }
    let app = AXUIElementCreateApplication(pid)
    AXUIElementSetMessagingTimeout(app, 0.15)
    guard let bar = Focus.attr(app, kAXMenuBarAttribute),
      CFGetTypeID(bar) == AXUIElementGetTypeID(),
      let edit = children(bar as! AXUIElement).first(where: {
        Focus.attr($0, kAXTitleAttribute) as? String == "Edit"
      }), let menu = children(edit).first
    else { return nil }
    return children(menu).first {
      Focus.attr($0, kAXTitleAttribute) as? String == title
        && Focus.attr($0, kAXRoleAttribute) as? String == kAXMenuItemRole
        && Focus.attr($0, kAXEnabledAttribute) as? Bool == true
    }
  }

  func pressCopy(in host: NSRunningApplication, revision: Int) -> Bool {
    guard active(in: host), let item = editItem("Copy"), active(in: host),
      NSPasteboard.general.changeCount == revision
    else { return false }
    return AXUIElementPerformAction(item, kAXPressAction as CFString) == .success
  }
}

struct Focus {
  let host: NSRunningApplication
  let element: AXUIElement?
  let selection: Selection
  let editable: Bool
  let source: SelectionSource
  var origin: SourceWindow? = nil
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
  static func current(trace: Bool = false) -> Focus? {
    guard let host = NSWorkspace.shared.frontmostApplication else { return nil }
    return inspect(host, source: .accessibility, trace: trace)
  }

  static func inspect(
    _ host: NSRunningApplication, source: SelectionSource, supplied: Selection? = nil,
    trace: Bool = false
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
    if trace {
      CaptureLog.record(
        .ax, role: result.field.flatMap { attr($0, kAXRoleAttribute) as? String },
        length: result.text?.utf16.count ?? 0)
    }
    guard let field = result.field else { return withoutField(trusted: true) }
    let text = Selection.usable(result.text)
    guard supplied != nil || text != nil else { return nil }
    let role = attr(field, kAXRoleAttribute) as? String
    var flag = DarwinBoolean(false)
    let status = AXUIElementIsAttributeSettable(field, kAXValueAttribute as CFString, &flag)
    let origin = SourceWindow(host)
    let writable = source.editable(
      trusted: true, role: role,
      settable: status == .success ? flag.boolValue : nil,
      explicit: attr(field, "AXEditable") as? Bool,
      canvasPaste: origin.docsEditor(containing: field)
        && origin.editItem("Paste") != nil)
    let matches: Bool
    if let supplied, let text, supplied.text != text {
      matches =
        source == .commandCopy && origin.docsEditor(containing: field)
        && Selection.docsCopyMatches(supplied.text, observed: text)
    } else {
      matches = true
    }
    var range = CFRange()
    if let value = attr(field, kAXSelectedTextRangeAttribute),
      CFGetTypeID(value) == AXValueGetTypeID(), AXValueGetType(value as! AXValue) == .cfRange
    {
      _ = AXValueGetValue(value as! AXValue, .cfRange, &range)
    }
    guard let selection = Selection(text ?? supplied?.text, range: text == nil ? nil : range) else {
      return nil
    }
    return Focus(
      host: host, element: field, selection: selection, editable: writable && matches,
      source: source, origin: origin)
  }

  var needsCanvasCopy: Bool {
    guard let element, let origin else { return false }
    return origin.docsEditor(containing: element)
  }

  func valid(requireSelection: Bool = false) -> Bool {
    guard Self.eligible(host), origin?.active(in: host) != false else { return false }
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
  static func waitForRelease(
    flags: () -> CGEventFlags = { CGEventSource.flagsState(.hidSystemState) }
  ) async {
    let extra: CGEventFlags = [.maskControl, .maskAlternate, .maskShift]
    for _ in 0..<10 {
      if flags().intersection(extra).isEmpty { return }
      try? await Task.sleep(nanoseconds: 15_000_000)
    }
  }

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
  static func query(_ provider: Provider) -> [String: Any] {
    [
      kSecClass as String: kSecClassGenericPassword, kSecAttrService as String: "in.jimit.Margin",
      kSecAttrAccount as String: provider.rawValue,
    ]
  }
  static func read(_ provider: Provider) -> String? {
    var q = query(provider)
    q[kSecReturnData as String] = true
    var result: CFTypeRef?
    guard SecItemCopyMatching(q as CFDictionary, &result) == errSecSuccess,
      let data = result as? Data
    else { return nil }
    return String(data: data, encoding: .utf8)
  }
  static func save(_ key: String, _ provider: Provider) -> Bool {
    let q = query(provider)
    let value = [kSecValueData as String: Data(key.utf8)]
    let status = SecItemUpdate(q as CFDictionary, value as CFDictionary)
    if status == errSecItemNotFound {
      return SecItemAdd(q.merging(value) { $1 } as CFDictionary, nil) == errSecSuccess
    }
    return status == errSecSuccess
  }
}
