import Foundation
enum LLMError: LocalizedError {
    case invalidURL
    case httpError(Int, String)
    case badResponse
    var errorDescription: String? {
        switch self {
        case .invalidURL:              return "Base URL 格式不正确"
        case .httpError(let c, let b): return "HTTP \(c)：\(b)"
        case .badResponse:             return "服务端返回异常"
        }
    }
}
struct StreamDelta {
    var content: String?
    var reasoning: String?
}
struct LLMClient {
    let provider: ProviderConfig
    private var base: String {
        var s = provider.baseURL.trimmingCharacters(in: .whitespacesAndNewlines)
        while s.hasSuffix("/") { s.removeLast() }
        return s
    }
    private func makeRequest(path: String, method: String) throws -> URLRequest {
        guard let url = URL(string: base + path) else { throw LLMError.invalidURL }
        var req = URLRequest(url: url)
        req.httpMethod = method
        req.timeoutInterval = 120
        req.setValue(provider.authStyle.headerValue(provider.apiKey),
                     forHTTPHeaderField: provider.authStyle.headerName)
        req.setValue("application/json", forHTTPHeaderField: "Content-Type")
        return req
    }
    func fetchModels() async throws -> [String] {
        let req = try makeRequest(path: "/models", method: "GET")
        let (data, resp) = try await URLSession.shared.data(for: req)
        guard let http = resp as? HTTPURLResponse else { throw LLMError.badResponse }
        guard (200..<300).contains(http.statusCode) else {
            throw LLMError.httpError(http.statusCode, String(data: data, encoding: .utf8) ?? "")
        }
        struct ModelList: Decodable {
            struct Item: Decodable { let id: String }
            let data: [Item]
        }
        return try JSONDecoder().decode(ModelList.self, from: data).data.map(\.id).sorted()
    }
    func stream(model: String, messages: [ChatMessage]) -> AsyncThrowingStream<StreamDelta, Error> {
        let this = self
        return AsyncThrowingStream { continuation in
            let task = Task {
                do {
                    var req = try this.makeRequest(path: "/chat/completions", method: "POST")
                    let payload: [String: Any] = [
                        "model": model,
                        "stream": true,
                        "messages": messages.map { ["role": $0.role, "content": $0.content] }
                    ]
                    req.httpBody = try JSONSerialization.data(withJSONObject: payload)
                    let (bytes, resp) = try await URLSession.shared.bytes(for: req)
                    guard let http = resp as? HTTPURLResponse else { throw LLMError.badResponse }
                    guard (200..<300).contains(http.statusCode) else {
                        var body = ""
                        for try await line in bytes.lines { body += line }
                        throw LLMError.httpError(http.statusCode, String(body.prefix(400)))
                    }
                    for try await line in bytes.lines {
                        guard line.hasPrefix("data:") else { continue }
                        let raw = line.dropFirst(5).trimmingCharacters(in: .whitespaces)
                        if raw == "[DONE]" { break }
                        guard let data = raw.data(using: .utf8) else { continue }
                        guard let obj = (try? JSONSerialization.jsonObject(with: data)) as? [String: Any] else { continue }
                        guard let choices = obj["choices"] as? [[String: Any]],
                              let first = choices.first else { continue }
                        var content: String?
                        var reasoning: String?
                        if let delta = first["delta"] as? [String: Any] {
                            content = delta["content"] as? String
                            reasoning = (delta["reasoning_content"] as? String)
                                ?? (delta["reasoning"] as? String)
                        } else if let msg = first["message"] as? [String: Any] {
                            content = msg["content"] as? String
                            reasoning = msg["reasoning_content"] as? String
                        }
                        if content != nil || reasoning != nil {
                            continuation.yield(StreamDelta(content: content, reasoning: reasoning))
                        }
                    }
                    continuation.finish()
                } catch {
                    continuation.finish(throwing: error)
                }
            }
            continuation.onTermination = { _ in task.cancel() }
        }
    }
}
