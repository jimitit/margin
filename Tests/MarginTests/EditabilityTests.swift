import Testing

@testable import Margin

@Test func editableSignals() {
  let source = SelectionSource.accessibility
  for role in ["AXTextField", "AXTextArea", "AXComboBox"] {
    #expect(source.editable(trusted: true, role: role, settable: false, explicit: nil))
    #expect(!source.editable(trusted: true, role: role, settable: false, explicit: false))
  }
  #expect(source.editable(trusted: true, role: "AXGroup", settable: true, explicit: nil))
  #expect(source.editable(trusted: true, role: "AXWebArea", settable: false, explicit: true))
  #expect(ResultAction.decide(editable: true, preset: 0) == .replaceNow)
  for i in 1...4 { #expect(ResultAction.decide(editable: true, preset: i) == .review) }
}

@Test func readOnlyNeverPastes() {
  for source in [SelectionSource.service, .accessibility, .commandCopy] {
    for role in ["AXStaticText", "AXWebArea", "AXGroup", "AXDocument"] {
      let editable = source.editable(trusted: true, role: role, settable: false, explicit: nil)
      #expect(!editable)
      for i in 0...4 {
        #expect(ResultAction.decide(editable: editable, preset: i) == .copy)
      }
    }
  }
}

@Test func missingAXOnlyAllowsTrustedHotkeyFallback() {
  for source in [SelectionSource.service, .accessibility, .commandCopy] {
    let denied = source.editable(trusted: false, role: "AXTextArea", settable: true, explicit: true)
    #expect(ResultAction.decide(editable: denied, preset: 0) == .copy)
    let unavailable = source.editable(trusted: true, role: nil, settable: nil, explicit: nil)
    #expect(unavailable == (source == .commandCopy))
    #expect(!source.editable(trusted: true, role: nil, settable: false, explicit: nil))
  }
}
