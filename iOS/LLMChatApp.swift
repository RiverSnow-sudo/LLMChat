import SwiftUI
@main
struct LLMChatApp: App {
    @StateObject private var store = ChatStore()
    init() {
        CrashLogger.shared.install()
    }
    @AppStorage("themeMode") private var themeMode = "system"
    private var colorScheme: ColorScheme? {
        switch themeMode {
        case "dark": return .dark
        case "light": return .light
        default: return nil
        }
    }
    var body: some Scene {
        WindowGroup {
            ConversationListView()
                .environmentObject(store)
                .preferredColorScheme(colorScheme)
                .animation(.easeInOut(duration: 0.35), value: themeMode)
        }
    }
}
