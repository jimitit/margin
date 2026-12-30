import Cocoa
import Testing

@testable import Margin

@MainActor @Test func multiItemClipboard() throws {
  let b = NSPasteboard.withUniqueName()
  defer { b.releaseGlobally() }
  let a = NSPasteboardItem()
  let c = NSPasteboardItem()
  a.setString("old", forType: .string)
  a.setData(Data(#"{\rtf1 old}"#.utf8), forType: .rtf)
  c.setString("second", forType: .string)
  #expect(b.writeObjects([a, c]))
  let saved = try #require(Snapshot(b))
  b.clearContents()
  b.setString("old\nsecond!", forType: .string)
  #expect(b.string(forType: .string) == "old\nsecond!")
  let version = b.changeCount
  #expect(saved.restore(b, ifOwned: version))
  #expect(b.pasteboardItems?.last?.string(forType: .string) == "second")
  #expect(b.pasteboardItems?.first?.data(forType: .rtf) == Data(#"{\rtf1 old}"#.utf8))
  #expect(!saved.restore(b, ifOwned: version))
  #expect(b.string(forType: .string) == "old\nsecond")
}

@Test func requests() throws {
  for i in 0...4 {
    let e = Edit("hello @Mira https://example.com `x=1`", i, "make firmer")
    #expect(e.system.contains(i == 4 ? "make firmer" : Edit.directives[i]))
    #expect(e.system.contains("em dashes"))
    #expect(!e.masked.contains("@Mira"))
    #expect(try e.restore(e.masked) == e.source)
    #expect(throws: Problem.unsafe) { try e.restore(e.masked + " —") }
    #expect(throws: Problem.unsafe) { try e.restore("missing") }
    let req = try e.request(key: "dummy", model: Edit.models[0], provider: .anthropic)
    #expect(req.url?.absoluteString == "https://api.anthropic.com/v1/messages")
    #expect(req.value(forHTTPHeaderField: "x-api-key") == "dummy")
    #expect(req.httpMethod == "POST")
    let body = try JSONSerialization.jsonObject(with: req.httpBody!) as! [String: Any]
    #expect(body["model"] as? String == "claude-sonnet-5-5")
    #expect((body["thinking"] as? [String: String])?["type"] == "between_tools")
    #expect((body["messages"] as? [[String: String]])?.first?["content"] == e.masked)
    let route = try e.request(key: "dummy2", model: Edit.models[1], provider: .openRouter)
    #expect(route.url?.host == "openrouter.ai")
    #expect(route.value(forHTTPHeaderField: "Authorization") == "Bearer dummy2")
    #expect(route.value(forHTTPHeaderField: "x-api-key") == nil)
  }
}
@Test func parsing() throws {
  let e = Edit("hello", 0)
  #expect(
    try e.parse(
      Data(#"{"content":[{"type":"text","text":"Hi!"}],"stop_reason":"end_turn"}"#.utf8), 200)
      == "Hi!")
  #expect(
    try e.parse(
      Data(#"{"choices":[{"finish_reason":"stop","message":{"content":"Hi"}}]}"#.utf8), 200,
      provider: .openRouter) == "Hi")
  for (status, p) in [
    (401, Problem.key), (429, .limit), (500, .server), (503, .server), (200, .response),
    (400, .response),
  ] {
    #expect(throws: p) { try e.parse(Data(), status) }
  }
  #expect(throws: Problem.response) {
    try e.parse(
      Data(#"{"content":[{"type":"text","text":"partial"}],"stop_reason":"max_tokens"}"#.utf8), 200)
  }
  #expect(Problem.network(URLError(.timedOut)) == .timeout)
  #expect(Problem.network(URLError(.notConnectedToInternet)) == .offline)
}
@Test func boundaries() throws {
  #expect(throws: Problem.empty) { try Edit.validate(" \n") }
  try Edit.validate(String(repeating: "ક", count: 10000))
  #expect(throws: Problem.large) { try Edit.validate(String(repeating: "x", count: 20001)) }
  for s in ["   નમસ્તે 👨‍👩‍👧‍👧 @મીત \n", "Email <@U0123> about `foo—bar`", "https://foo.com/1?x=y"] {
    let e = Edit(s, 0)
    #expect(try e.restore(e.masked) == s)
  }
}
@Test func differences() {
  for (a, b) in [
    ("hello world", "hello there"), ("hi", ""), ("", "🌿"), ("a a a", "a a"), ("કેમ છો", "કેમ છો?"),
    ("a\nb", "b\na"), (String(repeating: "a ", count: 5000), "new text"),
  ] {
    let d = Span.diff(a, b)
    #expect(d.filter { $0.kind <= 0 }.map(\.text).joined() == a)
    #expect(d.filter { $0.kind >= 0 }.map(\.text).joined() == b)
  }
}
@Test func privacy() {
  for id in [
    "com.apple.Terminal", "com.microsoft.VSCode", "com.jetbrains.Idea",
    "com.agilebits.onepassword7", "com.1password.1password", "com.apple.dt.Xcode",
  ] {
    #expect(Guardrail.skip(id, secure: false, automatic: true))
  }
  #expect(Guardrail.skip("com.apple.Safari", secure: true, automatic: false))
  #expect(Guardrail.skip("com.bitwarden.desktop", secure: false, automatic: false, block: ""))
  #expect(!Guardrail.skip("com.tinyspeck.slackmacgap", secure: false, automatic: true))
  #expect(
    Guardrail.skip("com.tinyspeck.slackmacgap", secure: false, automatic: true, block: "Slack"))
}
@Test func largeAndCancellation() async throws {
  let editor = Edit(String(repeating: "a", count: 10000), 0)
  #expect(try editor.restore(editor.masked) == editor.source)
  let task = Task {
    try await editor.run(key: "demo", model: Edit.models[0], provider: .anthropic, mock: true)
  }
  task.cancel()
  do {
    _ = try await task.value
    Issue.record("Cancellation ignored")
  } catch is CancellationError {}
}
@Test func mockPresets() async throws {
  let input = "I just wanted to check if we can send teh file to @Sam `now`."
  var outputs = Set<String>()
  for i in 0...4 {
    let result = try await Edit(input, i, "confirm").run(
      key: "demo", model: Edit.models[0], provider: .anthropic, mock: true)
    #expect(result.hasSuffix("@Sam `now`."))
    #expect(!result.contains("teh"))
    outputs.insert(result)
  }
  #expect(outputs.count == 5)
}

@Test func modelPolicies() throws {
  for model in Edit.models {
    let req = try Edit("test", 0).request(key: "demo", model: model, provider: .anthropic)
    let json = try JSONSerialization.jsonObject(with: req.httpBody!) as! [String: Any]
    let thinking = (json["thinking"] as? [String: String])?["type"]
    if model == Edit.models[1] {
      #expect(thinking == "disabled")
    } else {
      #expect((json["output_config"] as? [String: String])?["effort"] == "low")
      if model == Edit.models[2] { #expect(thinking == nil) }
    }
  }
}
