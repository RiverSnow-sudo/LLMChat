import Foundation

struct DeepSeekSearchClient {
    let provider: ProviderConfig

    private var base: String {
        var s = provider.baseURL.trimmingCharacters(in: .whitespacesAndNewlines)
        while s.hasSuffix("/") { s.removeLast() }
        return s
    }

    private func messagesEndpoint() -> URL? {
        guard let u = URL(string: base), let scheme = u.scheme, let host = u.host else { return nil }
        var path = u.path
        if path.contains("anthropic") {
            if !path.hasSuffix("/v1") { path += "/v1" }
            return URL(string: "\(scheme)://\(host)\(path)/messages")
        }
        return URL(string: "\(scheme)://\(host)/anthropic/v1/messages")
    }

    func search(_ query: String) async throws -> String {
        guard let url = messagesEndpoint() else { throw WebSearchError.invalidURL }
        let textContent: [[String: Any]] = [["type": "text", "text": "Perform a web search for the query: \(query)"]]
        let messages: [[String: Any]] = [["role": "user", "content": textContent]]
        let tools: [[String: Any]] = [["type": "web_search_20250305", "name": "web_search", "max_uses": 5]]
        let candidates = ["deepseek-v4-flash", "deepseek-flash", "deepseek-chat"]
        var lastError: Error = WebSearchError.badResponse
        for model in candidates {
            var req = URLRequest(url: url)
            req.httpMethod = "POST"
            req.timeoutInterval = 120
            req.setValue("application/json", forHTTPHeaderField: "Content-Type")
            req.setValue("2023-06-01", forHTTPHeaderField: "anthropic-version")
            req.setValue("LLMChat/1.0", forHTTPHeaderField: "User-Agent")
            if provider.authStyle == .deepseekAccount {
                req.setValue(provider.apiKey, forHTTPHeaderField: "x-dsh-auth-token")
            } else {
                req.setValue("Bearer \(provider.apiKey)", forHTTPHeaderField: "Authorization")
                req.setValue(provider.apiKey, forHTTPHeaderField: "x-api-key")
            }
            let body: [String: Any] = [
                "model": model,
                "max_tokens": 4096,
                "messages": messages,
                "tools": tools,
                "thinking": ["type": "disabled"]
            ]
            req.httpBody = try JSONSerialization.data(withJSONObject: body)
            do {
                let (data, resp) = try await URLSession.shared.data(for: req)
                guard let http = resp as? HTTPURLResponse else { lastError = WebSearchError.badResponse; continue }
                guard (200..<300).contains(http.statusCode) else {
                    let bodyStr = String(data: data, encoding: .utf8) ?? ""
                    lastError = WebSearchError.httpError(http.statusCode, bodyStr)
                    if http.statusCode == 400 || http.statusCode == 404 { continue }
                    throw lastError
                }
                let obj = try JSONSerialization.jsonObject(with: data) as? [String: Any] ?? [:]
                let result = parse(obj, query: query)
                if !result.isEmpty { return result }
                lastError = WebSearchError.badResponse
            } catch let e as WebSearchError {
                lastError = e
                if case .httpError(let code, _) = e, code != 400 && code != 404 { throw e }
            } catch {
                lastError = error
            }
        }
        throw lastError
    }

    private func parse(_ obj: [String: Any], query: String) -> String {
        let blocks = obj["content"] as? [[String: Any]] ?? []
        var citations: [String: String] = [:]
        for b in blocks where (b["type"] as? String) == "text" {
            for c in (b["citations"] as? [[String: Any]] ?? []) {
                if let u = c["url"] as? String, let ct = c["cited_text"] as? String, !u.isEmpty, !ct.isEmpty, citations[u] == nil {
                    citations[u] = ct
                }
            }
        }
        var seen = Set<String>()
        var lines: [String] = []
        var index = 0
        for b in blocks where (b["type"] as? String) == "web_search_tool_result" {
            let items = b["content"] as? [[String: Any]] ?? []
            for item in items {
                guard (item["type"] as? String) == "web_search_result",
                      let link = item["url"] as? String, !link.isEmpty,
                      !seen.contains(link) else { continue }
                seen.insert(link)
                index += 1
                let title = item["title"] as? String ?? ""
                var snippet = item["snippet"] as? String ?? ""
                if snippet.isEmpty { snippet = citations[link] ?? "" }
                lines.append("\(index). \(title)\n\(link)\n\(String(snippet.prefix(500)))")
            }
        }
        return lines.prefix(6).joined(separator: "\n\n")
    }
}
