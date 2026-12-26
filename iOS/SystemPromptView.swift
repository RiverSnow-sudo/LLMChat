import SwiftUI
struct SystemPromptView: View {
    @EnvironmentObject var store: ChatStore
    var body: some View {
        Form {
            Section {
                TextEditor(text: $store.systemPrompt)
                    .frame(minHeight: 180)
                    .onChange(of: store.systemPrompt) { _, _ in
                        store.persist()
                        store.syncSettings()
                    }
            } header: {
                Text("System Prompt")
            } footer: {
                Text("留空则不发送 system 消息。")
            }
        }
        .navigationTitle("System Prompt")
        .navigationBarTitleDisplayMode(.inline)
    }
}
