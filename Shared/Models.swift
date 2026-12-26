import Foundation
struct ChatMessage: Codable, Identifiable, Equatable {
    var id: UUID = UUID()
    var role: String
    var content: String
    var reasoning: String? = nil
    var createdAt: Date = Date()
    var modelName: String? = nil
}
struct Conversation: Codable, Identifiable, Equatable {
    var id: UUID = UUID()
    var title: String = "新对话"
    var messages: [ChatMessage] = []
    var updatedAt: Date = Date()
    var isPinned: Bool = false
    init(id: UUID = UUID(), title: String = "新对话", messages: [ChatMessage] = [], updatedAt: Date = Date(), isPinned: Bool = false) {
        self.id = id
        self.title = title
        self.messages = messages
        self.updatedAt = updatedAt
        self.isPinned = isPinned
    }
    enum CodingKeys: String, CodingKey {
        case id, title, messages, updatedAt, isPinned
    }
    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = try c.decodeIfPresent(UUID.self, forKey: .id) ?? UUID()
        title = try c.decodeIfPresent(String.self, forKey: .title) ?? "新对话"
        messages = try c.decodeIfPresent([ChatMessage].self, forKey: .messages) ?? []
        updatedAt = try c.decodeIfPresent(Date.self, forKey: .updatedAt) ?? Date()
        isPinned = try c.decodeIfPresent(Bool.self, forKey: .isPinned) ?? false
    }
    func encode(to encoder: Encoder) throws {
        var c = encoder.container(keyedBy: CodingKeys.self)
        try c.encode(id, forKey: .id)
        try c.encode(title, forKey: .title)
        try c.encode(messages, forKey: .messages)
        try c.encode(updatedAt, forKey: .updatedAt)
        try c.encode(isPinned, forKey: .isPinned)
    }
}
