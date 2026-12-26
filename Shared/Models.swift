import Foundation
struct ChatAttachment: Codable, Identifiable, Equatable {
    var id: UUID = UUID()
    var name: String
    var mimeType: String
    var base64: String
}
struct ChatMessage: Codable, Identifiable, Equatable {
    var id: UUID = UUID()
    var role: String
    var content: String
    var reasoning: String? = nil
    var createdAt: Date = Date()
    var modelName: String? = nil
    var attachments: [ChatAttachment]? = nil
}
struct Conversation: Codable, Identifiable, Equatable {
    var id: UUID = UUID()
    var title: String = "新对话"
    var messages: [ChatMessage] = []
    var updatedAt: Date = Date()
    var isPinned: Bool = false
    var systemPrompt: String = ""
    var avatarBase64: String? = nil
    init(id: UUID = UUID(), title: String = "新对话", messages: [ChatMessage] = [], updatedAt: Date = Date(), isPinned: Bool = false, systemPrompt: String = "", avatarBase64: String? = nil) {
        self.id = id
        self.title = title
        self.messages = messages
        self.updatedAt = updatedAt
        self.isPinned = isPinned
        self.systemPrompt = systemPrompt
        self.avatarBase64 = avatarBase64
    }
    enum CodingKeys: String, CodingKey {
        case id, title, messages, updatedAt, isPinned, systemPrompt, avatarBase64
    }
    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = try c.decodeIfPresent(UUID.self, forKey: .id) ?? UUID()
        title = try c.decodeIfPresent(String.self, forKey: .title) ?? "新对话"
        messages = try c.decodeIfPresent([ChatMessage].self, forKey: .messages) ?? []
        updatedAt = try c.decodeIfPresent(Date.self, forKey: .updatedAt) ?? Date()
        isPinned = try c.decodeIfPresent(Bool.self, forKey: .isPinned) ?? false
        systemPrompt = try c.decodeIfPresent(String.self, forKey: .systemPrompt) ?? ""
        avatarBase64 = try c.decodeIfPresent(String.self, forKey: .avatarBase64)
    }
    func encode(to encoder: Encoder) throws {
        var c = encoder.container(keyedBy: CodingKeys.self)
        try c.encode(id, forKey: .id)
        try c.encode(title, forKey: .title)
        try c.encode(messages, forKey: .messages)
        try c.encode(updatedAt, forKey: .updatedAt)
        try c.encode(isPinned, forKey: .isPinned)
        try c.encode(systemPrompt, forKey: .systemPrompt)
        try c.encodeIfPresent(avatarBase64, forKey: .avatarBase64)
    }
}
