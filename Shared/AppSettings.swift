import Foundation
struct AppSettings: Codable, Equatable {
    var systemPrompt: String = ""
    var deepThinking: Bool = false
    var webSearch: Bool = false
    var selectedProviderID: UUID? = nil
    var selectedModel: String = ""
    var searchConfig: SearchConfig = SearchConfig()
    /// 每个模型各自独立的长期记忆，key 是模型名。
    var modelMemories: [String: String] = [:]
    /// 是否在每轮回复后自动让模型更新记忆。
    var autoMemory: Bool = true
    init(systemPrompt: String = "", deepThinking: Bool = false, webSearch: Bool = false, selectedProviderID: UUID? = nil, selectedModel: String = "", searchConfig: SearchConfig = SearchConfig(), modelMemories: [String: String] = [:], autoMemory: Bool = true) {
        self.systemPrompt = systemPrompt
        self.deepThinking = deepThinking
        self.webSearch = webSearch
        self.selectedProviderID = selectedProviderID
        self.selectedModel = selectedModel
        self.searchConfig = searchConfig
        self.modelMemories = modelMemories
        self.autoMemory = autoMemory
    }
    enum CodingKeys: String, CodingKey {
        case systemPrompt, deepThinking, webSearch, selectedProviderID, selectedModel, searchConfig, modelMemories, autoMemory
    }
    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        systemPrompt = try c.decodeIfPresent(String.self, forKey: .systemPrompt) ?? ""
        deepThinking = try c.decodeIfPresent(Bool.self, forKey: .deepThinking) ?? false
        webSearch = try c.decodeIfPresent(Bool.self, forKey: .webSearch) ?? false
        selectedProviderID = try c.decodeIfPresent(UUID.self, forKey: .selectedProviderID)
        selectedModel = try c.decodeIfPresent(String.self, forKey: .selectedModel) ?? ""
        searchConfig = try c.decodeIfPresent(SearchConfig.self, forKey: .searchConfig) ?? SearchConfig()
        modelMemories = try c.decodeIfPresent([String: String].self, forKey: .modelMemories) ?? [:]
        autoMemory = try c.decodeIfPresent(Bool.self, forKey: .autoMemory) ?? true
    }
}
