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
    private let convURL: URL
    init() {
        let dir = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0]
        convURL = dir.appendingPathComponent("conversations.json")
        loadConversations()
        loadProviders()
        loadSelection()
        if selectedProviderID == nil { selectedProviderID = providers.first?.id }
        if selectedModel.isEmpty { selectedModel = providers.first?.models.first ?? "" }
        SyncManager.shared.onReceiveConversations = { [weak self] list in
            self?.mergeRemote(list)
        }
        SyncManager.shared.onReceiveProviders = { [weak self] list in
            self?.providers = list
            self?.persist()
        }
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
    func persist() {
        let enc = JSONEncoder()
        enc.dateEncodingStrategy = .iso8601
        if let d = try? enc.encode(conversations) { try? d.write(to: convURL) }
        if let d = try? enc.encode(providers), let s = String(data: d, encoding: .utf8) {
            KeychainStore.save(s, key: "providers")
        }
        UserDefaults.standard.set(selectedProviderID?.uuidString, forKey: "selProvider")
        UserDefaults.standard.set(selectedModel, forKey: "selModel")
    }
    func persistAndSync() {
        persist()
        SyncManager.shared.sendConversations(conversations)
        SyncManager.shared.sendProviders(providers)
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
        lastError = nil
        append(ChatMessage(role: "user", content: trimmed), to: conversationID)
        let history = conversations.first { $0.id == conversationID }?.messages ?? []
        let client = LLMClient(provider: provider)
        isStreaming = true
        streamingText = ""
        streamingReasoning = ""
        Task { [weak self] in
            guard let self else { return }
            do {
                for try await delta in client.stream(model: model, messages: history) {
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
