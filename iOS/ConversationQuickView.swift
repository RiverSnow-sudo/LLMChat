import SwiftUI
struct ConversationQuickView: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.colorScheme) private var colorScheme
    let conversation: Conversation
    var body: some View {
        NavigationStack {
            ScrollView {
                LazyVStack(alignment: .leading, spacing: 10) {
                    if conversation.messages.isEmpty {
                        Text("空对话").foregroundStyle(.secondary)
                    }
                    ForEach(conversation.messages) { m in
                        VStack(alignment: .leading, spacing: 4) {
                            Text(m.role == "user" ? "你" : "AI")
                                .font(.caption).foregroundStyle(.secondary)
                            Text(m.content)
                        }
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(10)
                        .background(m.role == "user" ? Color.accentColor.opacity(0.12) : Color.gray.opacity(0.12))
                        .cornerRadius(14)
                    }
                }
                .padding()
            }
            .background(AppTheme.background(colorScheme).ignoresSafeArea())
            .navigationTitle(conversation.title)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("关闭") { dismiss() }
                }
            }
        }
    }
}
