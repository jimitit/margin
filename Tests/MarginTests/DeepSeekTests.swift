import Foundation
import Security
import Testing

@testable import Margin

@Test func deepSeekRequest() throws {
  let edit = Edit("Send teh notes to @Mira.", 0)
  for (input, expected) in [
    (" ", "deepseek-chat"), ("deepseek-reasoner", "deepseek-reasoner"),
    (" custom-name ", "custom-name"),
  ] {
    let request = try edit.request(key: "dummy", model: input, provider: .deepSeek)
    #expect(request.url?.absoluteString == "https://api.deepseek.com/chat/completions")
    #expect(request.httpMethod == "POST")
    #expect(request.value(forHTTPHeaderField: "Authorization") == "Bearer dummy")
    #expect(request.value(forHTTPHeaderField: "Content-Type") == "application/json")
    #expect(request.value(forHTTPHeaderField: "x-api-key") == nil)
    #expect(request.value(forHTTPHeaderField: "anthropic-version") == nil)
    #expect(request.timeoutInterval == 25)
    let body = try #require(JSONSerialization.jsonObject(with: request.httpBody!) as? [String: Any])
    #expect(body["model"] as? String == expected)
    #expect(
      body["messages"] as? [[String: String]] == [
        ["role": "system", "content": edit.system], ["role": "user", "content": edit.masked],
      ])
    #expect(body["thinking"] == nil && body["output_config"] == nil)
  }
}

@Test func deepSeekCompletion() throws {
  let edit = Edit("Hi", 0)
  let data = Data(
    #"{"choices":[{"finish_reason":"stop","message":{"reasoning_content":"ignored","content":"Hello!"}}]}"#
      .utf8)
  #expect(try edit.parse(data, 200, provider: .deepSeek) == "Hello!")
  let partial = Data(
    #"{"choices":[{"finish_reason":"length","message":{"content":"partial"}}]}"#.utf8)
  #expect(throws: Problem.response) { try edit.parse(partial, 200, provider: .deepSeek) }
  #expect(throws: Problem.unsafe) { try Edit("Hi @Mira", 0).parse(data, 200, provider: .deepSeek) }
}

@Test func deepSeekFailures() {
  for (status, expected) in [
    (401, Problem.key), (402, .quota), (429, .limit), (503, .server), (200, .response),
  ] {
    #expect(throws: expected) { try Edit("Hi", 0).parse(Data(), status, provider: .deepSeek) }
  }
  #expect(Problem.network(URLError(.timedOut)) == .timeout)
}

@Test func separateProviderAccountsAndMigration() {
  let accounts = Provider.allCases.compactMap {
    Vault.query($0)[kSecAttrAccount as String] as? String
  }
  #expect(accounts == ["Anthropic", "OpenRouter", "DeepSeek"])
  #expect(Set(accounts).count == Provider.allCases.count)
  #expect(Provider.restored(nil, legacyRouter: true) == .openRouter)
  #expect(Provider.restored(nil, legacyRouter: false) == .anthropic)
  #expect(Provider.restored("DeepSeek", legacyRouter: true) == .deepSeek)
}

@Test func legacyDeepSeekModelFallback() throws {
  let error = Data(#"{"error":{"message":"Model Not Exist"}}"#.utf8)
  for name in ["deepseek-chat", "deepseek-reasoner", "custom"] {
    let req = try Edit("Hi", 0).request(key: "dummy", model: name, provider: .deepSeek)
    let retry = try Provider.deepSeek.fallbackRequest(req, status: 400, data: error)
    if name == "custom" {
      #expect(retry == nil)
      continue
    }
    let next = try #require(retry)
    #expect(next.url == req.url)
    let body = try #require(JSONSerialization.jsonObject(with: next.httpBody!) as? [String: Any])
    #expect(body["model"] as? String == "deepseek-flash")
    #expect(
      (body["thinking"] as? [String: String])?["type"]
        == (name == "deepseek-chat" ? "disabled" : "enabled"))
    #expect(try Provider.deepSeek.fallbackRequest(next, status: 400, data: error) == nil)
    #expect(try Provider.openRouter.fallbackRequest(req, status: 400, data: error) == nil)
    #expect(try Provider.deepSeek.fallbackRequest(req, status: 400, data: Data()) == nil)
    for status in [401, 402, 429, 500] {
      #expect(try Provider.deepSeek.fallbackRequest(req, status: status, data: error) == nil)
    }
  }
}

@Test func deepSeekDemo() async throws {
  let result = try await Edit("The files is ready.", 0).run(
    key: "demo", model: "deepseek-chat", provider: .deepSeek, mock: true)
  #expect(result == "The files are ready.")
}
