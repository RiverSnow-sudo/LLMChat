import SwiftUI
struct ConversationSystemPromptView: View {
    @EnvironmentObject var store: ChatStore
    @Environment(\.colorScheme) private var colorScheme
    let conversationID: UUID
    @State private var text = ""
    private var conversation: Conversation? {
        store.conversations.first { $0.id == conversationID }
    }
    var body: some View {
        Form {
            Section {
                TextEditor(text: $text)
                    .frame(minHeight: 180)
                    .onChange(of: text) { _, newValue in
                        store.setConversationSystemPrompt(conversationID, prompt: newValue)
                    }
            } header: {
                Text("本条对话的 System Prompt")
            } footer: {
                Text("留空则使用设置里的全局 System Prompt。")
            }
        }
        .scrollDismissesKeyboard(.immediately)
        .captureColorSchemeBackground()
        .navigationTitle("System Prompt")
        .navigationBarTitleDisplayMode(.inline)
        .onAppear {
            text = conversation?.systemPrompt ?? ""
        }
    }
}
