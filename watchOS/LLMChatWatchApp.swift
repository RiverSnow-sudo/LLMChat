import SwiftUI
@main
struct LLMChatWatchApp: App {
    @StateObject private var store = ChatStore()
    var body: some Scene {
        WindowGroup {
            WatchRootView().environmentObject(store)
        }
    }
}
