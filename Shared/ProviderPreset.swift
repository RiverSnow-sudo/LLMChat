import Foundation
enum AuthStyle: String, Codable, CaseIterable {
    case bearer
    case xApiKey
    case deepseekAccount
    var headerName: String {
        switch self {
        case .bearer: return "Authorization"
        case .xApiKey: return "x-api-key"
        case .deepseekAccount: return "x-dsh-auth-token"
        }
    }
    func headerValue(_ key: String) -> String {
        switch self {
        case .bearer: return "Bearer \(key)"
        case .xApiKey: return key
        case .deepseekAccount: return key
        }
    }
}
struct ProviderConfig: Codable, Identifiable, Equatable {
    var id: UUID = UUID()
    var name: String
    var baseURL: String
    var apiKey: String = ""
    var authStyle: AuthStyle = .bearer
    var models: [String] = []
}
struct ProviderPreset: Identifiable {
    var id: String { name }
    let name: String
    let baseURL: String
    let authStyle: AuthStyle
    let models: [String]
}
enum ProviderPresets {
    static let all: [ProviderPreset] = [
        .init(name: "OpenRouter", baseURL: "https://openrouter.ai/api/v1",
              authStyle: .bearer, models: []),
        .init(name: "OpenAI", baseURL: "https://api.openai.com/v1",
              authStyle: .bearer, models: ["gpt-4o-mini", "gpt-4o"]),
        .init(name: "Anthropic", baseURL: "https://api.anthropic.com/v1",
              authStyle: .xApiKey, models: []),
        .init(name: "Gemini", baseURL: "https://generativelanguage.googleapis.com/v1beta/openai",
              authStyle: .bearer, models: []),
        .init(name: "DeepSeek", baseURL: "https://api.deepseek.com/v1",
              authStyle: .bearer, models: ["deepseek-chat", "deepseek-reasoner"]),
        .init(name: "Moonshot", baseURL: "https://api.moonshot.cn/v1",
              authStyle: .bearer, models: ["moonshot-v1-8k"]),
        .init(name: "通义千问", baseURL: "https://dashscope.aliyuncs.com/compatible-mode/v1",
              authStyle: .bearer, models: ["qwen-plus"]),
        .init(name: "智谱GLM", baseURL: "https://open.bigmodel.cn/api/paas/v4",
              authStyle: .bearer, models: ["glm-4-flash"]),
        .init(name: "自定义", baseURL: "", authStyle: .bearer, models: [])
    ]
}
