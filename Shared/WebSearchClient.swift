import Foundation
enum SearchProviderType: String, CaseIterable, Codable {
    case tavily
    case serper
}
struct SearchConfig: Codable, Equatable {
    var provider: SearchProviderType = .tavily
    var apiKey: String = ""
}
enum WebSearchError: LocalizedError {
    case missingKey
    case invalidURL
    case badResponse
    case httpError(Int, String)
    var errorDescription: String? {
        switch self {
        case .missingKey: return "联网搜索需要 DeepSeek 服务商或 DeepSeek Harness 账号"
        case .invalidURL: return "搜索服务地址无效"
        case .badResponse: return "搜索服务返回异常"
        case .httpError(let c, let b): return "搜索 HTTP \(c)：\(String(b.prefix(200)))"
        }
    }
}
struct WebSearchClient {
    let config: SearchConfig
    func search(_ query: String) async throws -> String {
        let key = config.apiKey.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !key.isEmpty else { throw WebSearchError.missingKey }
        switch config.provider {
        case .tavily:
            return try await searchTavily(query: query, key: key)
        case .serper:
            return try await searchSerper(query: query, key: key)
        }
    }
    private func makeRequest(url: URL, headers: [String: String], body: [String: Any]) throws -> URLRequest {
        var req = URLRequest(url: url)
        req.httpMethod = "POST"
        req.timeoutInterval = 60
        req.setValue("application/json", forHTTPHeaderField: "Content-Type")
        for (k, v) in headers { req.setValue(v, forHTTPHeaderField: k) }
        req.httpBody = try JSONSerialization.data(withJSONObject: body)
        return req
    }
    private func searchTavily(query: String, key: String) async throws -> String {
        guard let url = URL(string: "https://api.tavily.com/search") else { throw WebSearchError.invalidURL }
        let req = try makeRequest(url: url, headers: ["Authorization": "Bearer \(key)"],
                                  body: ["query": query, "max_results": 5, "search_depth": "basic"])
        let (data, resp) = try await URLSession.shared.data(for: req)
        guard let http = resp as? HTTPURLResponse else { throw WebSearchError.badResponse }
        guard (200..<300).contains(http.statusCode) else {
            throw WebSearchError.httpError(http.statusCode, String(data: data, encoding: .utf8) ?? "")
        }
        guard let obj = try JSONSerialization.jsonObject(with: data) as? [String: Any],
              let results = obj["results"] as? [[String: Any]] else { throw WebSearchError.badResponse }
        return results.prefix(5).enumerated().map { (i, r) -> String in
            let title = r["title"] as? String ?? ""
            let link = r["url"] as? String ?? ""
            let content = (r["content"] as? String ?? "").prefix(500)
            return "\(i + 1). \(title)\n\(link)\n\(content)"
        }.joined(separator: "\n\n")
    }
    private func searchSerper(query: String, key: String) async throws -> String {
        guard let url = URL(string: "https://google.serper.dev/search") else { throw WebSearchError.invalidURL }
        let req = try makeRequest(url: url, headers: ["X-API-KEY": key], body: ["q": query])
        let (data, resp) = try await URLSession.shared.data(for: req)
        guard let http = resp as? HTTPURLResponse else { throw WebSearchError.badResponse }
        guard (200..<300).contains(http.statusCode) else {
            throw WebSearchError.httpError(http.statusCode, String(data: data, encoding: .utf8) ?? "")
        }
        guard let obj = try JSONSerialization.jsonObject(with: data) as? [String: Any],
              let results = obj["organic"] as? [[String: Any]] else { throw WebSearchError.badResponse }
        return results.prefix(5).enumerated().map { (i, r) -> String in
            let title = r["title"] as? String ?? ""
            let link = r["link"] as? String ?? ""
            let snippet = (r["snippet"] as? String ?? "").prefix(500)
            return "\(i + 1). \(title)\n\(link)\n\(snippet)"
        }.joined(separator: "\n\n")
    }
}
