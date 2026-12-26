import Foundation
@MainActor
final class ChatStore: ObservableObject {
    @Published var conversations: [Conversation] = []
    @Published var providers: [ProviderConfig] = []
    @Published var selectedProviderID: UUID?
    @Published var selectedModel: String = ""
    @Published var isStreaming = false
    @Published var streamingText = ""
    @Published var streamingReasoning = ""
    @Published var lastError: String?
    @Published var systemPrompt: String = ""
    @Published var deepThinking = false
    @Published var webSearch = false
    @Published var searchConfig = SearchConfig()
    private let convURL: URL
    init() {
        let dir = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0]
        convURL = dir.appendingPathComponent("conversations.json")
        loadConversations()
        loadProviders()
        loadSelection()
        loadSystemPrompt()
        loadSearchOptions()
        if selectedProviderID == nil { selectedProviderID = providers.first?.id }
        if selectedModel.isEmpty { selectedModel = providers.first?.models.first ?? "" }
        SyncManager.shared.onReceiveConversations = { [weak self] list in
            self?.mergeRemote(list)
        }
        SyncManager.shared.onReceiveProviders = { [weak self] list in
            self?.providers = list
            self?.persist()
        }
        SyncManager.shared.onReceiveSettings = { [weak self] s in
            self?.applySettings(s)
        }
        DeepSeekAccountManager.shared.onToken = { [weak self] token in
            self?.applyDeepSeekAccountToken(token)
        }
    }
    func applyDeepSeekAccountToken(_ token: String) {
        if let i = providers.firstIndex(where: { $0.authStyle == .deepseekAccount }) {
            providers[i].apiKey = token
            if providers[i].name.isEmpty { providers[i].name = "DeepSeek Harness" }
            if providers[i].baseURL.isEmpty { providers[i].baseURL = "https://api.deepseek.com/anthropic" }
            if providers[i].models.isEmpty { providers[i].models = ["deepseek-flash", "deepseek-v4-pro"] }
            selectedProviderID = providers[i].id
            if selectedModel.isEmpty { selectedModel = providers[i].models.first ?? "" }
            persistAndSync()
        } else {
            var p = ProviderConfig(name: "DeepSeek Harness",
                                   baseURL: "https://api.deepseek.com/anthropic",
                                   authStyle: .deepseekAccount,
                                   models: ["deepseek-flash", "deepseek-v4-pro"])
            p.apiKey = token
            providers.append(p)
            selectedProviderID = p.id
            selectedModel = p.models.first ?? ""
            persistAndSync()
        }
    }
    func signOutDeepSeekAccount() {
        if let i = providers.firstIndex(where: { $0.authStyle == .deepseekAccount }) {
            let token = providers[i].apiKey
            let removedID = providers[i].id
            if !token.isEmpty { DeepSeekAccountManager.shared.signOut(token: token) }
            providers.remove(at: i)
            if selectedProviderID == removedID {
                selectedProviderID = providers.first?.id
                selectedModel = providers.first?.models.first ?? ""
            }
            KeychainStore.save("", key: "deepseekAccountToken")
            persistAndSync()
        }
    }
    var appSettings: AppSettings {
        AppSettings(systemPrompt: systemPrompt, deepThinking: deepThinking, webSearch: webSearch,
                    selectedProviderID: selectedProviderID, selectedModel: selectedModel,
                    searchConfig: searchConfig)
    }
    func syncSettings() {
        SyncManager.shared.sendSettings(appSettings)
    }
    func applySettings(_ s: AppSettings) {
        systemPrompt = s.systemPrompt
        deepThinking = s.deepThinking
        webSearch = s.webSearch
        selectedProviderID = s.selectedProviderID
        selectedModel = s.selectedModel
        searchConfig = s.searchConfig
        persist()
    }
    var displayConversations: [Conversation] {
        conversations.sorted { a, b in
            if a.isPinned != b.isPinned { return a.isPinned }
            return a.updatedAt > b.updatedAt
        }
    }
    private func loadConversations() {
        let dec = JSONDecoder()
        dec.dateDecodingStrategy = .iso8601
        if let d = try? Data(contentsOf: convURL),
           let list = try? dec.decode([Conversation].self, from: d) {
            conversations = list
        }
    }
    private func loadProviders() {
        guard let s = KeychainStore.load(key: "providers"),
              let d = s.data(using: .utf8) else { return }
        if let list = try? JSONDecoder().decode([ProviderConfig].self, from: d) {
            providers = list
        }
    }
    private func loadSelection() {
        if let s = UserDefaults.standard.string(forKey: "selProvider") {
            selectedProviderID = UUID(uuidString: s)
        }
        selectedModel = UserDefaults.standard.string(forKey: "selModel") ?? ""
    }
    private func loadSystemPrompt() {
        systemPrompt = UserDefaults.standard.string(forKey: "systemPrompt") ?? ""
    }
    private func loadSearchOptions() {
        deepThinking = UserDefaults.standard.bool(forKey: "deepThinking")
        webSearch = UserDefaults.standard.bool(forKey: "webSearch")
        if let s = KeychainStore.load(key: "searchConfig"), let d = s.data(using: .utf8),
           let cfg = try? JSONDecoder().decode(SearchConfig.self, from: d) {
            searchConfig = cfg
        }
    }
    func persist() {
        let enc = JSONEncoder()
        enc.dateEncodingStrategy = .iso8601
        if let d = try? enc.encode(conversations) { try? d.write(to: convURL) }
        if let d = try? enc.encode(providers), let s = String(data: d, encoding: .utf8) {
            KeychainStore.save(s, key: "providers")
        }
        UserDefaults.standard.set(selectedProviderID?.uuidString, forKey: "selProvider")
        UserDefaults.standard.set(selectedModel, forKey: "selModel")
        UserDefaults.standard.set(systemPrompt, forKey: "systemPrompt")
        UserDefaults.standard.set(deepThinking, forKey: "deepThinking")
        UserDefaults.standard.set(webSearch, forKey: "webSearch")
        if let d = try? JSONEncoder().encode(searchConfig), let s = String(data: d, encoding: .utf8) {
            KeychainStore.save(s, key: "searchConfig")
        }
    }
    func persistAndSync() {
        persist()
        SyncManager.shared.sendConversations(conversations)
        SyncManager.shared.sendProviders(providers)
        SyncManager.shared.sendSettings(appSettings)
    }
    private func mergeRemote(_ remote: [Conversation]) {
        var merged = conversations
        for r in remote {
            if let i = merged.firstIndex(where: { $0.id == r.id }) {
                if r.updatedAt > merged[i].updatedAt { merged[i] = r }
            } else {
                merged.append(r)
            }
        }
        conversations = merged.sorted { a, b in
            if a.isPinned != b.isPinned { return a.isPinned }
            return a.updatedAt > b.updatedAt
        }
        persist()
    }
    @discardableResult
    func newConversation() -> Conversation {
        let c = Conversation(title: "新对话", messages: [], updatedAt: Date())
        conversations.insert(c, at: 0)
        persistAndSync()
        return c
    }
    func deleteConversation(_ id: UUID) {
        conversations.removeAll { $0.id == id }
        persistAndSync()
    }
    func renameConversation(_ id: UUID, title: String) {
        let t = title.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !t.isEmpty, let i = conversations.firstIndex(where: { $0.id == id }) else { return }
        conversations[i].title = t
        conversations[i].updatedAt = Date()
        persistAndSync()
    }
    func togglePinned(_ id: UUID) {
        guard let i = conversations.firstIndex(where: { $0.id == id }) else { return }
        conversations[i].isPinned.toggle()
        conversations[i].updatedAt = Date()
        persistAndSync()
    }
    func append(_ message: ChatMessage, to conversationID: UUID) {
        guard let i = conversations.firstIndex(where: { $0.id == conversationID }) else { return }
        conversations[i].messages.append(message)
        conversations[i].updatedAt = Date()
        if conversations[i].title == "新对话", message.role == "user" {
            conversations[i].title = String(message.content.prefix(20))
        }
        persistAndSync()
    }
    func streamSideQuestion(_ question: String, conversationID: UUID) -> AsyncThrowingStream<StreamDelta, Error> {
        let trimmed = question.trimmingCharacters(in: .whitespacesAndNewlines)
        guard let provider = providers.first(where: { $0.id == selectedProviderID }) ?? providers.first else {
            return AsyncThrowingStream { $0.finish(throwing: LLMError.streamError("请先在设置里添加 API 服务商")) }
        }
        guard !selectedModel.isEmpty else {
            return AsyncThrowingStream { $0.finish(throwing: LLMError.streamError("请先选择模型")) }
        }
        guard !trimmed.isEmpty else {
            return AsyncThrowingStream { $0.finish() }
        }
        var messages = conversations.first { $0.id == conversationID }?.messages ?? []
        let sys = systemPrompt.trimmingCharacters(in: .whitespacesAndNewlines)
        if !sys.isEmpty { messages.insert(ChatMessage(role: "system", content: sys), at: 0) }
        messages.append(ChatMessage(role: "user", content: trimmed))
        let client = LLMClient(provider: provider)
        let thinking = deepThinking
        return client.stream(model: selectedModel, messages: messages, thinking: thinking)
    }
    func send(_ text: String, conversationID: UUID) {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty, !isStreaming else { return }
        guard let provider = providers.first(where: { $0.id == selectedProviderID }) ?? providers.first else {
            lastError = "请先在设置里添加 API 服务商"
            return
        }
        let model = selectedModel
        guard !model.isEmpty else {
            lastError = "请先选择模型"
            return
        }
        if webSearch, searchConfig.apiKey.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            lastError = "请先在设置里填写联网搜索 API Key"
            return
        }
        lastError = nil
        append(ChatMessage(role: "user", content: trimmed), to: conversationID)
        let history = conversations.first { $0.id == conversationID }?.messages ?? []
        let sys = systemPrompt.trimmingCharacters(in: .whitespacesAndNewlines)
        var requestMessages = history
        if !sys.isEmpty { requestMessages.insert(ChatMessage(role: "system", content: sys), at: 0) }
        let client = LLMClient(provider: provider)
        let useThinking = deepThinking
        let useSearch = webSearch
        let cfg = searchConfig
        isStreaming = true
        streamingText = ""
        streamingReasoning = ""
        Task { [weak self] in
            guard let self else { return }
            var messages = requestMessages
            if useSearch {
                do {
                    let results = try await WebSearchClient(config: cfg).search(trimmed)
                    if !results.isEmpty {
                        let searchMsg = ChatMessage(role: "system", content: "以下是联网搜索结果，请结合结果回答并注明来源：\n\n\(results)")
                        if messages.first?.role == "system" {
                            messages.insert(searchMsg, at: 1)
                        } else {
                            messages.insert(searchMsg, at: 0)
                        }
                    }
                } catch {
                    self.lastError = "联网搜索失败：\(error.localizedDescription)"
                }
            }
            do {
                for try await delta in client.stream(model: model, messages: messages, thinking: useThinking) {
                    if let r = delta.reasoning { self.streamingReasoning += r }
                    if let c = delta.content { self.streamingText += c }
                }
            } catch {
                self.lastError = error.localizedDescription
            }
            if !self.streamingText.isEmpty || !self.streamingReasoning.isEmpty {
                let reply = ChatMessage(
                    role: "assistant",
                    content: self.streamingText,
                    reasoning: self.streamingReasoning.isEmpty ? nil : self.streamingReasoning,
                    modelName: model
                )
                self.append(reply, to: conversationID)
            }
            self.isStreaming = false
            self.streamingText = ""
            self.streamingReasoning = ""
        }
    }
}
