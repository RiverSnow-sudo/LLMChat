import Foundation
struct AppSettings: Codable, Equatable {
    var systemPrompt: String = ""
    var deepThinking: Bool = false
    var webSearch: Bool = false
    var selectedProviderID: UUID? = nil
    var selectedModel: String = ""
    var searchConfig: SearchConfig = SearchConfig()
    init(systemPrompt: String = "", deepThinking: Bool = false, webSearch: Bool = false, selectedProviderID: UUID? = nil, selectedModel: String = "", searchConfig: SearchConfig = SearchConfig()) {
        self.systemPrompt = systemPrompt
        self.deepThinking = deepThinking
        self.webSearch = webSearch
        self.selectedProviderID = selectedProviderID
        self.selectedModel = selectedModel
        self.searchConfig = searchConfig
    }
}
