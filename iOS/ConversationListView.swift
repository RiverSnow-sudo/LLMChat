import SwiftUI
struct ConversationListView: View {
    @EnvironmentObject var store: ChatStore
    @State private var showSettings = false
    @State private var path: [UUID] = []
    @State private var renameTarget: Conversation?
    @State private var renameText = ""
    @State private var quickViewTarget: Conversation?

    private var items: [Conversation] { store.displayConversations }

    var body: some View {
        NavigationStack(path: $path) {
            List {
                ForEach(items) { conv in
                    NavigationLink(value: conv.id) {
                        VStack(alignment: .leading, spacing: 4) {
                            HStack(spacing: 6) {
                                if conv.isPinned {
                                    Image(systemName: "pin.fill").font(.caption2).foregroundStyle(.secondary)
                                }
                                Text(conv.title).font(.headline)
                            }
                            Text(conv.messages.last?.content ?? "空对话")
                                .font(.caption)
                                .foregroundStyle(.secondary)
                                .lineLimit(1)
                        }
                    }
                    .contextMenu {
                        Button {
                            renameText = conv.title
                            renameTarget = conv
                        } label: {
                            Label("重命名", systemImage: "pencil")
                        }
                        Button {
                            store.togglePinned(conv.id)
                        } label: {
                            Label(conv.isPinned ? "取消置顶" : "置顶", systemImage: conv.isPinned ? "pin.slash" : "pin")
                        }
                        Button {
                            quickViewTarget = conv
                        } label: {
                            Label("快速查看", systemImage: "eye")
                        }
                    } preview: {
                        ConversationPreviewCard(conversation: conv)
                    }
                }
                .onDelete { idx in
                    for i in idx { store.deleteConversation(items[i].id) }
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
                ChatView(conversationID: id, path: $path)
            }
            .sheet(item: $quickViewTarget) { conv in
                ConversationQuickView(conversation: conv)
            }
            .alert("重命名对话", isPresented: Binding(
                get: { renameTarget != nil },
                set: { if !$0 { renameTarget = nil } }
            )) {
                TextField("标题", text: $renameText)
                Button("取消", role: .cancel) { renameTarget = nil }
                Button("确定") {
                    if let t = renameTarget { store.renameConversation(t.id, title: renameText) }
                    renameTarget = nil
                }
            }
        }
        .sheet(isPresented: $showSettings) {
            ProviderSettingsView()
        }
    }
}
struct ConversationPreviewCard: View {
    let conversation: Conversation
    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(conversation.title).font(.headline)
            Text(conversation.messages.last?.content ?? "空对话")
                .font(.caption)
                .foregroundStyle(.secondary)
                .lineLimit(4)
        }
        .padding()
        .frame(width: 260, alignment: .leading)
        .background(Color(.secondarySystemBackground))
        .cornerRadius(18)
    }
}
