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
    /// 模型的自定义显示名称，key 是真实模型名。
    var modelAliases: [String: String] = [:]
    /// 默认推理强度：low / high / max。
    var reasoningEffort: String = "high"
    /// 每个模型自己的推理强度：off / low / high / max。
    var modelReasoning: [String: String] = [:]
    init(systemPrompt: String = "", deepThinking: Bool = false, webSearch: Bool = false, selectedProviderID: UUID? = nil, selectedModel: String = "", searchConfig: SearchConfig = SearchConfig(), modelMemories: [String: String] = [:], autoMemory: Bool = true, modelAliases: [String: String] = [:], reasoningEffort: String = "high", modelReasoning: [String: String] = [:]) {
        self.systemPrompt = systemPrompt
        self.deepThinking = deepThinking
        self.webSearch = webSearch
        self.selectedProviderID = selectedProviderID
        self.selectedModel = selectedModel
        self.searchConfig = searchConfig
        self.modelMemories = modelMemories
        self.autoMemory = autoMemory
        self.modelAliases = modelAliases
        self.reasoningEffort = reasoningEffort
        self.modelReasoning = modelReasoning
    }
    enum CodingKeys: String, CodingKey {
        case systemPrompt, deepThinking, webSearch, selectedProviderID, selectedModel, searchConfig, modelMemories, autoMemory, modelAliases, reasoningEffort, modelReasoning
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
        modelAliases = try c.decodeIfPresent([String: String].self, forKey: .modelAliases) ?? [:]
        reasoningEffort = try c.decodeIfPresent(String.self, forKey: .reasoningEffort) ?? "high"
        modelReasoning = try c.decodeIfPresent([String: String].self, forKey: .modelReasoning) ?? [:]
    }
}
