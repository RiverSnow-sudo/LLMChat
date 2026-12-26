import Foundation
enum LLMError: LocalizedError {
    case invalidURL
    case httpError(Int, String)
    case badResponse
    case streamError(String)
    var errorDescription: String? {
        switch self {
        case .invalidURL:              return "Base URL 格式不正确"
        case .httpError(let c, let b): return "HTTP \(c)：\(b)"
        case .badResponse:             return "服务端返回异常"
        case .streamError(let m):      return m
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
        var req: URLRequest
        if provider.authStyle == .deepseekAccount {
            guard let u = URL(string: base), let scheme = u.scheme, let host = u.host,
                  let url = URL(string: "\(scheme)://\(host)/models") else { throw LLMError.invalidURL }
            req = URLRequest(url: url)
            req.httpMethod = "GET"
            req.timeoutInterval = 120
            req.setValue(provider.apiKey, forHTTPHeaderField: "x-dsh-auth-token")
            req.setValue("application/json", forHTTPHeaderField: "Content-Type")
        } else {
            req = try makeRequest(path: "/models", method: "GET")
        }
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
    private func vendor() -> String {
        let b = provider.baseURL.lowercased()
        let n = provider.name.lowercased()
        if b.contains("deepseek") || n.contains("deepseek") { return "deepseek" }
        if b.contains("dashscope") || n.contains("通义") || n.contains("qwen") { return "dashscope" }
        if b.contains("openrouter") { return "openrouter" }
        if b.contains("bigmodel") || n.contains("智谱") || n.contains("glm") { return "zhipu" }
        if b.contains("generativelanguage") || n.contains("gemini") { return "gemini" }
        if b.contains("api.openai.com") || n == "openai" { return "openai" }
        if b.contains("anthropic") || n.contains("claude") { return "anthropic" }
        if b.contains("moonshot") || n.contains("kimi") { return "moonshot" }
        return "generic"
    }
    private func chatContent(for m: ChatMessage) -> Any {
        guard let atts = m.attachments, !atts.isEmpty else { return m.content }
        var parts: [[String: Any]] = []
        if !m.content.isEmpty {
            parts.append(["type": "text", "text": m.content])
        }
        for a in atts {
            if a.mimeType.hasPrefix("image/") {
                parts.append(["type": "image_url", "image_url": ["url": "data:\(a.mimeType);base64,\(a.base64)"]])
            }
        }
        return parts.isEmpty ? m.content : parts
    }
    private func messagesContent(for m: ChatMessage) -> [[String: Any]] {
        var parts: [[String: Any]] = []
        if !m.content.isEmpty {
            parts.append(["type": "text", "text": m.content])
        }
        if let atts = m.attachments {
            for a in atts where a.mimeType.hasPrefix("image/") {
                parts.append(["type": "image", "source": ["type": "base64", "media_type": a.mimeType, "data": a.base64]])
            }
        }
        return parts
    }
    private func applyThinkingOptions(to payload: inout [String: Any], thinking: Bool, effort: String) {
        let standardEffort = effort == "max" ? "high" : effort
        switch vendor() {
        case "deepseek":
            payload["thinking"] = ["type": thinking ? "enabled" : "disabled"]
        case "dashscope":
            payload["enable_thinking"] = thinking
        case "zhipu":
            payload["thinking"] = ["type": thinking ? "enabled" : "disabled"]
        case "openrouter":
            payload["reasoning"] = ["enabled": thinking, "effort": standardEffort]
        case "moonshot":
            payload["thinking"] = ["type": thinking ? "enabled" : "disabled"]
        case "openai":
            payload["reasoning_effort"] = thinking ? standardEffort : "minimal"
        case "gemini":
            payload["reasoning_effort"] = thinking ? standardEffort : "low"
        default:
            payload["reasoning_effort"] = thinking ? standardEffort : "low"
        }
    }
    private func openStream(_ req: URLRequest) async throws -> URLSession.AsyncBytes {
        let (bytes, resp) = try await URLSession.shared.bytes(for: req)
        guard let http = resp as? HTTPURLResponse else { throw LLMError.badResponse }
        guard (200..<300).contains(http.statusCode) else {
            var body = ""
            for try await line in bytes.lines { body += line }
            throw LLMError.httpError(http.statusCode, String(body.prefix(400)))
        }
        return bytes
    }
    func stream(model: String, messages: [ChatMessage], thinking: Bool = false, effort: String = "high") -> AsyncThrowingStream<StreamDelta, Error> {
        if provider.authStyle == .deepseekAccount {
            return streamMessages(model: model, messages: messages, thinking: thinking, effort: effort)
        }
        let this = self
        return AsyncThrowingStream { continuation in
            let task = Task {
                do {
                    var payload: [String: Any] = [
                        "model": model,
                        "stream": true,
                        "messages": messages.map { ["role": $0.role, "content": this.chatContent(for: $0)] }
                    ]
                    this.applyThinkingOptions(to: &payload, thinking: thinking, effort: effort)
                    let thinkingKeys = ["thinking", "enable_thinking", "reasoning", "reasoning_effort"]
                    let hasThinkingOption = thinkingKeys.contains { payload[$0] != nil }
                    var req = try this.makeRequest(path: "/chat/completions", method: "POST")
                    req.httpBody = try JSONSerialization.data(withJSONObject: payload)
                    var bytes: URLSession.AsyncBytes
                    do {
                        bytes = try await this.openStream(req)
                    } catch LLMError.httpError(let code, _) where code == 400 && hasThinkingOption {
                        var retryPayload = payload
                        for k in thinkingKeys {
                            retryPayload.removeValue(forKey: k)
                        }
                        var retryReq = try this.makeRequest(path: "/chat/completions", method: "POST")
                        retryReq.httpBody = try JSONSerialization.data(withJSONObject: retryPayload)
                        bytes = try await this.openStream(retryReq)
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
    private func streamMessages(model: String, messages: [ChatMessage], thinking: Bool, effort: String = "high") -> AsyncThrowingStream<StreamDelta, Error> {
        let this = self
        return AsyncThrowingStream { continuation in
            let task = Task {
                do {
                    var systemParts: [String] = []
                    var wire: [[String: Any]] = []
                    for m in messages {
                        if m.role == "system" { systemParts.append(m.content); continue }
                        let role = m.role == "assistant" ? "assistant" : "user"
                        wire.append(["role": role, "content": this.messagesContent(for: m)])
                    }
                    var payload: [String: Any] = [
                        "model": model,
                        "stream": true,
                        "max_tokens": 8192,
                        "messages": wire
                    ]
                    if !systemParts.isEmpty { payload["system"] = systemParts.joined(separator: "\n\n") }
                    if thinking {
                        payload["thinking"] = ["type": "enabled"]
                        payload["output_config"] = ["effort": effort]
                    } else {
                        payload["thinking"] = ["type": "disabled"]
                    }
                    var req = try this.makeRequest(path: "/v1/messages", method: "POST")
                    req.setValue("text/event-stream", forHTTPHeaderField: "Accept")
                    req.setValue("2023-06-01", forHTTPHeaderField: "anthropic-version")
                    req.setValue("LLMChat/1.0", forHTTPHeaderField: "User-Agent")
                    req.httpBody = try JSONSerialization.data(withJSONObject: payload)
                    let (bytes, resp) = try await URLSession.shared.bytes(for: req)
                    guard let http = resp as? HTTPURLResponse else { throw LLMError.badResponse }
                    guard (200..<300).contains(http.statusCode) else {
                        var body = ""
                        for try await line in bytes.lines { body += line }
                        throw LLMError.httpError(http.statusCode, String(body.prefix(400)))
                    }
                    var finished = false
                    for try await line in bytes.lines {
                        guard line.hasPrefix("data:") else { continue }
                        let raw = line.dropFirst(5).trimmingCharacters(in: .whitespaces)
                        if raw.isEmpty { continue }
                        guard let data = raw.data(using: .utf8) else { continue }
                        guard let obj = (try? JSONSerialization.jsonObject(with: data)) as? [String: Any] else { continue }
                        let type = obj["type"] as? String ?? ""
                        if type == "content_block_start" {
                            if let block = obj["content_block"] as? [String: Any] {
                                let bt = block["type"] as? String ?? ""
                                if bt == "text", let text = block["text"] as? String, !text.isEmpty {
                                    continuation.yield(StreamDelta(content: text, reasoning: nil))
                                } else if bt == "thinking", let text = block["thinking"] as? String, !text.isEmpty {
                                    continuation.yield(StreamDelta(content: nil, reasoning: text))
                                }
                            }
                        } else if type == "content_block_delta" {
                            if let delta = obj["delta"] as? [String: Any] {
                                let dt = delta["type"] as? String ?? ""
                                if dt == "text_delta", let text = delta["text"] as? String {
                                    continuation.yield(StreamDelta(content: text, reasoning: nil))
                                } else if dt == "thinking_delta", let text = delta["thinking"] as? String {
                                    continuation.yield(StreamDelta(content: nil, reasoning: text))
                                }
                            }
                        } else if type == "error" {
                            let errObj = obj["error"] as? [String: Any]
                            let msg = (errObj?["message"] as? String) ?? "服务端返回错误"
                            throw LLMError.streamError(msg)
                        } else if type == "message_stop" {
                            finished = true
                        }
                        if finished { break }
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
