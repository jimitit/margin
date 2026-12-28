import Foundation

enum Provider: String, CaseIterable {
  case anthropic = "Anthropic"
  case openRouter = "OpenRouter"
  case deepSeek = "DeepSeek"

  var endpoint: URL {
    switch self {
    case .anthropic: return URL(string: "https://api.anthropic.com/v1/messages")!
    case .openRouter: return URL(string: "https://openrouter.ai/api/v1/chat/completions")!
    case .deepSeek: return URL(string: "https://api.deepseek.com/chat/completions")!
    }
  }

  static func restored(_ name: String?, legacyRouter: Bool) -> Provider {
    name.flatMap(Provider.init(rawValue:)) ?? (legacyRouter ? .openRouter : .anthropic)
  }

  static let defaultDeepSeekModel = "deepseek-chat"

  func model(_ input: String) -> String {
    guard self == .deepSeek else { return input }
    let name = input.trimmingCharacters(in: .whitespacesAndNewlines)
    return name.isEmpty ? Self.defaultDeepSeekModel : name
  }

  // The provider retired the two legacy names. Only retry an explicit model rejection.
  func fallbackRequest(_ original: URLRequest, status: Int, data: Data) throws -> URLRequest? {
    guard self == .deepSeek, status == 400 || status == 404,
      let response = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
      let error = response["error"] as? [String: Any],
      let body = original.httpBody,
      var payload = try JSONSerialization.jsonObject(with: body) as? [String: Any],
      let model = payload["model"] as? String,
      ["deepseek-chat", "deepseek-reasoner"].contains(model)
    else { return nil }
    let message = (error["message"] as? String ?? "").lowercased()
    guard
      error["code"] as? String == "model_not_found"
        || (message.contains("model")
          && [
            "not found", "does not exist", "not exist", "retired", "discontinued", "unavailable",
            "not supported",
          ].contains(where: message.contains))
    else { return nil }
    var retry = original
    payload["model"] = "deepseek-flash"
    payload["thinking"] = ["type": model == "deepseek-reasoner" ? "enabled" : "disabled"]
    retry.httpBody = try JSONSerialization.data(withJSONObject: payload)
    return retry
  }
}
