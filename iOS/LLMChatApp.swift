import SwiftUI
@main
struct LLMChatApp: App {
    @StateObject private var store = ChatStore()
    var body: some Scene {
        WindowGroup {
            ConversationListView()
                .environmentObject(store)
        }
    }
}
