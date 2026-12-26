import Foundation
struct QueuedSend {
    let conversationID: UUID
    let text: String
    let attachments: [ChatAttachment]
}
struct BackupPayload: Codable {
    var conversations: [Conversation]
    var systemPrompt: String
    var deepThinking: Bool
    var webSearch: Bool
    var selectedModel: String
    var modelMemories: [String: String]
    var autoMemory: Bool
}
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
    @Published var modelMemories: [String: String] = [:]
    @Published var autoMemory: Bool = true
    @Published var modelAliases: [String: String] = [:]
    @Published var reasoningEffort: String = "high"
    @Published var modelReasoning: [String: String] = [:]
    @Published var pendingSends: [QueuedSend] = []
    private var replyTask: Task<Void, Never>?
    private let convURL: URL
    init() {
        let dir = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0]
        convURL = dir.appendingPathComponent("conversations.json")
        loadConversations()
        loadProviders()
        loadSelection()
        loadSystemPrompt()
        loadSearchOptions()
        loadMemory()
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
                    searchConfig: searchConfig, modelMemories: modelMemories, autoMemory: autoMemory,
                    modelAliases: modelAliases, reasoningEffort: reasoningEffort,
                    modelReasoning: modelReasoning)
    }
    func syncSettings() {
        SyncManager.shared.sendSettings(appSettings)
    }
    private func applySettings(_ s: AppSettings) {
        systemPrompt = s.systemPrompt
        deepThinking = s.deepThinking
        webSearch = s.webSearch
        selectedProviderID = s.selectedProviderID
        selectedModel = s.selectedModel
        searchConfig = s.searchConfig
        modelMemories = s.modelMemories
        autoMemory = s.autoMemory
        modelAliases = s.modelAliases
        reasoningEffort = s.reasoningEffort
        modelReasoning = s.modelReasoning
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
    private func loadMemory() {
        autoMemory = UserDefaults.standard.object(forKey: "autoMemory") as? Bool ?? true
        reasoningEffort = UserDefaults.standard.string(forKey: "reasoningEffort") ?? "high"
        if let s = UserDefaults.standard.string(forKey: "modelReasoning"),
           let d = s.data(using: .utf8),
           let list = try? JSONDecoder().decode([String: String].self, from: d) {
            modelReasoning = list
        }
        if let s = UserDefaults.standard.string(forKey: "modelAliases"),
           let d = s.data(using: .utf8),
           let list = try? JSONDecoder().decode([String: String].self, from: d) {
            modelAliases = list
        }
        if let s = UserDefaults.standard.string(forKey: "modelMemories"),
           let d = s.data(using: .utf8),
           let list = try? JSONDecoder().decode([String: String].self, from: d) {
            modelMemories = list
        }
    }
    func modelMemory(for model: String) -> String {
        modelMemories[model] ?? ""
    }
    func displayName(for model: String) -> String {
        let alias = (modelAliases[model] ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        return alias.isEmpty ? model : alias
    }
    func setReasoningEffort(_ effort: String) {
        reasoningEffort = effort
        persist()
        syncSettings()
    }
    func reasoningEffort(for model: String) -> String {
        let v = (modelReasoning[model] ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        return v.isEmpty ? "high" : v
    }
    func setModelReasoning(_ model: String, level: String) {
        guard !model.isEmpty else { return }
        modelReasoning[model] = level
        persist()
        syncSettings()
    }
    func setModelAlias(_ model: String, alias: String) {
        guard !model.isEmpty else { return }
        let trimmed = alias.trimmingCharacters(in: .whitespacesAndNewlines)
        if trimmed.isEmpty {
            modelAliases.removeValue(forKey: model)
        } else {
            modelAliases[model] = trimmed
        }
        persist()
        syncSettings()
    }
    func setModelMemory(_ model: String, memory: String) {
        guard !model.isEmpty else { return }
        let trimmed = memory.trimmingCharacters(in: .whitespacesAndNewlines)
        if trimmed.isEmpty {
            modelMemories.removeValue(forKey: model)
        } else {
            modelMemories[model] = trimmed
        }
        persist()
        syncSettings()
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
        if let d = try? JSONEncoder().encode(modelMemories), let s = String(data: d, encoding: .utf8) {
            UserDefaults.standard.set(s, forKey: "modelMemories")
        }
        UserDefaults.standard.set(autoMemory, forKey: "autoMemory")
        if let d = try? JSONEncoder().encode(modelAliases), let s = String(data: d, encoding: .utf8) {
            UserDefaults.standard.set(s, forKey: "modelAliases")
        }
        UserDefaults.standard.set(reasoningEffort, forKey: "reasoningEffort")
        if let d = try? JSONEncoder().encode(modelReasoning), let s = String(data: d, encoding: .utf8) {
            UserDefaults.standard.set(s, forKey: "modelReasoning")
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
    func setConversationSystemPrompt(_ id: UUID, prompt: String) {
        guard let i = conversations.firstIndex(where: { $0.id == id }) else { return }
        conversations[i].systemPrompt = prompt
        conversations[i].updatedAt = Date()
        persistAndSync()
    }
    func setConversationAvatar(_ id: UUID, base64: String?) {
        guard let i = conversations.firstIndex(where: { $0.id == id }) else { return }
        conversations[i].avatarBase64 = base64
        conversations[i].updatedAt = Date()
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
        let convPrompt = conversations.first { $0.id == conversationID }?.systemPrompt.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        let sys = convPrompt.isEmpty ? systemPrompt.trimmingCharacters(in: .whitespacesAndNewlines) : convPrompt
        if !sys.isEmpty { messages.insert(ChatMessage(role: "system", content: sys), at: 0) }
        insertMemory(for: selectedModel, into: &messages)
        messages.append(ChatMessage(role: "user", content: trimmed))
        let client = LLMClient(provider: provider)
        let thinking = deepThinking
        let effort = reasoningEffort(for: selectedModel)
        return client.stream(model: selectedModel, messages: messages, thinking: thinking && effort != "off", effort: effort == "off" ? "high" : effort)
    }
    func send(_ text: String, conversationID: UUID, attachments: [ChatAttachment] = []) {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty || !attachments.isEmpty else { return }
        guard providers.first(where: { $0.id == selectedProviderID }) ?? providers.first != nil else {
            lastError = "请先在设置里添加 API 服务商"
            return
        }
        guard !selectedModel.isEmpty else {
            lastError = "请先选择模型"
            return
        }
        let deepSeekSearchProvider: ProviderConfig? = providers.first(where: { $0.authStyle == .deepseekAccount && !$0.apiKey.isEmpty })
            ?? providers.first(where: { ($0.name.lowercased().contains("deepseek") || $0.baseURL.lowercased().contains("deepseek")) && !$0.apiKey.isEmpty })
        if webSearch, deepSeekSearchProvider == nil {
            lastError = "联网搜索需要 DeepSeek 服务商或 DeepSeek Harness 账号"
            return
        }
        lastError = nil
        let userMessage = ChatMessage(role: "user", content: trimmed,
                                      attachments: attachments.isEmpty ? nil : attachments)
        append(userMessage, to: conversationID)
        if isStreaming {
            pendingSends.append(QueuedSend(conversationID: conversationID, text: trimmed, attachments: attachments))
            return
        }
        startReply(conversationID: conversationID)
    }

    private func startReply(conversationID: UUID) {
        guard let provider = providers.first(where: { $0.id == selectedProviderID }) ?? providers.first else {
            lastError = "请先在设置里添加 API 服务商"
            return
        }
        let model = selectedModel
        guard !model.isEmpty else {
            lastError = "请先选择模型"
            return
        }
        let deepSeekSearchProvider: ProviderConfig? = providers.first(where: { $0.authStyle == .deepseekAccount && !$0.apiKey.isEmpty })
            ?? providers.first(where: { ($0.name.lowercased().contains("deepseek") || $0.baseURL.lowercased().contains("deepseek")) && !$0.apiKey.isEmpty })
        if webSearch, deepSeekSearchProvider == nil {
            lastError = "联网搜索需要 DeepSeek 服务商或 DeepSeek Harness 账号"
            return
        }
        let history = conversations.first { $0.id == conversationID }?.messages ?? []
        guard !history.isEmpty else { return }
        let lastText = history.last(where: { $0.role == "user" })?.content ?? ""
        let trimmed = lastText.trimmingCharacters(in: .whitespacesAndNewlines)
        let convPrompt = conversations.first { $0.id == conversationID }?.systemPrompt.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        let sys = convPrompt.isEmpty ? systemPrompt.trimmingCharacters(in: .whitespacesAndNewlines) : convPrompt
        var requestMessages = history
        if !sys.isEmpty { requestMessages.insert(ChatMessage(role: "system", content: sys), at: 0) }
        insertMemory(for: model, into: &requestMessages)
        let client = LLMClient(provider: provider)
        let effort = reasoningEffort(for: model)
        let useThinking = deepThinking && effort != "off"
        let useSearch = webSearch
        let searchProvider = deepSeekSearchProvider
        isStreaming = true
        streamingText = ""
        streamingReasoning = ""
        replyTask = Task { [weak self] in
            guard let self else { return }
            var messages = requestMessages
            if useSearch {
                do {
                    guard let sp = searchProvider else { throw WebSearchError.missingKey }
                    let query = trimmed.isEmpty ? "描述这张图片或文件的内容" : trimmed
                    let results = try await DeepSeekSearchClient(provider: sp).search(query)
                    if !results.isEmpty {
                        let searchMsg = ChatMessage(role: "system", content: "以下是联网搜索结果，请结合结果回答并注明来源：\n\n\(results)")
                        if messages.first?.role == "system" {
                            messages.insert(searchMsg, at: 1)
                        } else {
                            messages.insert(searchMsg, at: 0)
                        }
                    }
                } catch {
                    if !Task.isCancelled {
                        self.lastError = "联网搜索失败：\(error.localizedDescription)"
                    }
                }
            }
            var wasStopped = false
            if !Task.isCancelled {
                do {
                    for try await delta in client.stream(model: model, messages: messages, thinking: useThinking, effort: effort == "off" ? "high" : effort) {
                        if Task.isCancelled { wasStopped = true; break }
                        if let r = delta.reasoning { self.streamingReasoning += r }
                        if let c = delta.content { self.streamingText += c }
                    }
                } catch {
                    if Task.isCancelled || (error as? URLError)?.code == .cancelled {
                        wasStopped = true
                    } else {
                        self.lastError = error.localizedDescription
                    }
                }
            } else {
                wasStopped = true
            }
            if Task.isCancelled { wasStopped = true }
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
            if !wasStopped {
                await self.generateTitleIfNeeded(for: conversationID)
                await self.updateMemoryIfNeeded(for: conversationID, model: model)
            }
            self.replyTask = nil
            self.flushPending(for: conversationID)
        }
    }

    /// 当前回复还在跑时用户插话：消息已经显示在对话里，等这轮回复结束后自动接着发。
    private func flushPending(for conversationID: UUID) {
        guard !isStreaming, pendingSends.contains(where: { $0.conversationID == conversationID }) else { return }
        pendingSends.removeAll { $0.conversationID == conversationID }
        startReply(conversationID: conversationID)
    }

    func stopStreaming() {
        replyTask?.cancel()
        if replyTask == nil {
            isStreaming = false
            streamingText = ""
            streamingReasoning = ""
        }
    }

    func regenerate(conversationID: UUID) {
        guard !isStreaming,
              let i = conversations.firstIndex(where: { $0.id == conversationID }) else { return }
        if let lastIdx = conversations[i].messages.lastIndex(where: { $0.role == "assistant" }) {
            conversations[i].messages.remove(at: lastIdx)
            conversations[i].updatedAt = Date()
            persistAndSync()
            startReply(conversationID: conversationID)
        }
    }

    func editAndResend(conversationID: UUID, messageID: UUID, newText: String) {
        guard !isStreaming,
              let i = conversations.firstIndex(where: { $0.id == conversationID }),
              let idx = conversations[i].messages.firstIndex(where: { $0.id == messageID }) else { return }
        let attachments = conversations[i].messages[idx].attachments ?? []
        conversations[i].messages.removeSubrange(idx...)
        conversations[i].updatedAt = Date()
        persistAndSync()
        send(newText, conversationID: conversationID, attachments: attachments)
    }

    func exportBackup() -> BackupPayload {
        BackupPayload(conversations: conversations,
                      systemPrompt: systemPrompt,
                      deepThinking: deepThinking,
                      webSearch: webSearch,
                      selectedModel: selectedModel,
                      modelMemories: modelMemories,
                      autoMemory: autoMemory)
    }

    @discardableResult
    func importBackup(_ p: BackupPayload) -> Int {
        var merged = conversations
        var added = 0
        for c in p.conversations {
            if let i = merged.firstIndex(where: { $0.id == c.id }) {
                if c.updatedAt > merged[i].updatedAt { merged[i] = c }
            } else {
                merged.append(c)
                added += 1
            }
        }
        conversations = merged.sorted { a, b in
            if a.isPinned != b.isPinned { return a.isPinned }
            return a.updatedAt > b.updatedAt
        }
        if !p.systemPrompt.isEmpty { systemPrompt = p.systemPrompt }
        deepThinking = p.deepThinking
        webSearch = p.webSearch
        if !p.modelMemories.isEmpty { modelMemories.merge(p.modelMemories) { _, new in new } }
        autoMemory = p.autoMemory
        if !p.selectedModel.isEmpty { selectedModel = p.selectedModel }
        persistAndSync()
        return added
    }

    /// 把该模型专属的记忆作为系统消息插入请求。
    private func insertMemory(for model: String, into messages: inout [ChatMessage]) {
        let mem = (modelMemories[model] ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        guard !mem.isEmpty else { return }
        let msg = ChatMessage(role: "system", content: "以下是你记住的关于用户的信息，回答时可以自然利用，不必刻意提及：\n\(mem)")
        if messages.first?.role == "system" {
            messages.insert(msg, at: 1)
        } else {
            messages.insert(msg, at: 0)
        }
    }

    /// 每轮回复结束后，让当前模型更新自己那份记忆。
    private func updateMemoryIfNeeded(for conversationID: UUID, model: String) async {
        guard autoMemory, !model.isEmpty else { return }
        guard let provider = providers.first(where: { $0.id == selectedProviderID }) ?? providers.first else { return }
        guard let conv = conversations.first(where: { $0.id == conversationID }) else { return }
        let lastUser = conv.messages.last(where: { $0.role == "user" })?.content ?? ""
        let lastReply = conv.messages.last(where: { $0.role == "assistant" })?.content ?? ""
        guard !lastUser.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { return }
        let existing = (modelMemories[model] ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        let prompt: String
        if existing.isEmpty {
            prompt = """
            请从下面这段对话中提取值得长期记住的关于用户的信息（比如称呼、年级、常学科目、学习目标、偏好和习惯等）。用简短的中文条目列出，每条一行，总长度不超过 800 字。如果没有任何值得记住的信息，只回复：无。

            用户：\(String(lastUser.prefix(600)))
            助手：\(String(lastReply.prefix(600)))
            """
        } else {
            prompt = """
            下面是你目前记住的关于用户的信息：
            \(existing)

            这是最新一轮对话：
            用户：\(String(lastUser.prefix(600)))
            助手：\(String(lastReply.prefix(600)))

            请更新记忆：保留仍然有效的内容，补充新的信息，删除已经过时的内容。用简短的中文条目列出，每条一行，总长度不超过 800 字。不需要改动就原样输出。只输出记忆内容本身。
            """
        }
        var raw = ""
        do {
            for try await delta in LLMClient(provider: provider).stream(
                model: model,
                messages: [ChatMessage(role: "user", content: prompt)],
                thinking: false
            ) {
                if let c = delta.content { raw += c }
            }
        } catch {
            return
        }
        var updated = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        updated = updated.trimmingCharacters(in: CharacterSet(charactersIn: "\"“”'‘’「」『』`"))
        if updated == "无" || updated == "无。" || updated == "无记忆" || updated == "None" { return }
        guard !updated.isEmpty, updated != existing else { return }
        if updated.count > 2000 { updated = String(updated.prefix(2000)) }
        modelMemories[model] = updated
        persist()
        syncSettings()
    }

    /// 对话还没有正式标题时，让模型根据第一轮对话起一个简短标题；失败则用第一句用户消息兜底。
    private func generateTitleIfNeeded(for conversationID: UUID) async {
        guard let conv = conversations.first(where: { $0.id == conversationID }),
              conv.title == "新对话" else { return }
        guard let provider = providers.first(where: { $0.id == selectedProviderID }) ?? providers.first,
              !selectedModel.isEmpty else { return }
        let firstUser = conv.messages.first(where: { $0.role == "user" })?.content ?? ""
        let lastReply = conv.messages.last(where: { $0.role == "assistant" })?.content ?? ""
        let userText = firstUser.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? "（用户发送了图片或文件）" : String(firstUser.prefix(400))
        let prompt = """
        请根据下面的对话起一个简短标题。要求：不超过 12 个字，使用中文，只输出标题本身，不要引号、标点、序号和解释。

        用户：\(userText)
        助手：\(String(lastReply.prefix(400)))
        """
        var raw = ""
        do {
            for try await delta in LLMClient(provider: provider).stream(
                model: selectedModel,
                messages: [ChatMessage(role: "user", content: prompt)],
                thinking: false
            ) {
                if let c = delta.content { raw += c }
            }
        } catch {
            raw = ""
        }
        var title = Self.cleanTitle(raw)
        if title.isEmpty {
            title = Self.cleanTitle(String(firstUser.prefix(20)))
        }
        guard !title.isEmpty,
              let i = conversations.firstIndex(where: { $0.id == conversationID }),
              conversations[i].title == "新对话" else { return }
        conversations[i].title = title
        conversations[i].updatedAt = Date()
        persistAndSync()
    }

    private static func cleanTitle(_ raw: String) -> String {
        var s = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        if let firstLine = s.split(whereSeparator: { $0.isNewline }).first {
            s = String(firstLine)
        }
        let junk = CharacterSet(charactersIn: " \t\"“”'‘’「」『』《》【】*#`：:。，,、！!？?")
        s = s.trimmingCharacters(in: junk)
        if s.hasPrefix("标题") {
            s = String(s.dropFirst(2)).trimmingCharacters(in: junk)
        }
        if s.count > 20 { s = String(s.prefix(20)) }
        return s
    }
}
