import SwiftUI
struct ConversationListView: View {
    @EnvironmentObject var store: ChatStore
    @State private var showSettings = false
    @State private var path: [UUID] = []
    var body: some View {
        NavigationStack(path: $path) {
            List {
                ForEach(store.conversations) { conv in
                    NavigationLink(value: conv.id) {
                        VStack(alignment: .leading, spacing: 4) {
                            Text(conv.title).font(.headline)
                            Text(conv.messages.last?.content ?? "空对话")
                                .font(.caption)
                                .foregroundStyle(.secondary)
                                .lineLimit(1)
                        }
                    }
                }
                .onDelete { idx in
                    for i in idx { store.deleteConversation(store.conversations[i].id) }
                }
            }
            .navigationTitle("对话")
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Button("设置") { showSettings = true }
                }
                ToolbarItem(placement: .topBarTrailing) {
                    Button {
                        let c = store.newConversation()
                        path = [c.id]
                    } label: {
                        Image(systemName: "square.and.pencil")
                    }
                }
            }
            .navigationDestination(for: UUID.self) { id in
                ChatView(conversationID: id)
            }
            .sheet(isPresented: $showSettings) {
                ProviderSettingsView()
            }
        }
    }
}
