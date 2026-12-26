import SwiftUI
struct ChatView: View {
    @EnvironmentObject var store: ChatStore
    let conversationID: UUID
    @State private var input = ""
    private var conversation: Conversation? {
        store.conversations.first { $0.id == conversationID }
    }
    var body: some View {
        VStack(spacing: 0) {
            ScrollViewReader { proxy in
                ScrollView {
                    LazyVStack(alignment: .leading, spacing: 10) {
                        ForEach(conversation?.messages ?? []) { msg in
                            MessageRow(message: msg).id(msg.id)
                        }
                        if store.isStreaming {
                            MessageRow(message: ChatMessage(
                                role: "assistant",
                                content: store.streamingText.isEmpty ? "…" : store.streamingText,
                                reasoning: store.streamingReasoning.isEmpty ? nil : store.streamingReasoning
                            ))
                            .id("streaming")
                        }
                    }
                    .padding()
                }
                .onChange(of: conversation?.messages.count ?? 0) { _, _ in
                    withAnimation { proxy.scrollTo("streaming", anchor: .bottom) }
                }
            }
            if let err = store.lastError {
                Text(err).font(.caption).foregroundStyle(.red).padding(.horizontal)
            }
            Divider()
            HStack(spacing: 8) {
                Menu {
                    ForEach(store.providers) { p in
                        Section(p.name) {
                            ForEach(p.models, id: \.self) { m in
                                Button(m) {
                                    store.selectedProviderID = p.id
                                    store.selectedModel = m
                                    store.persist()
                                }
                            }
                        }
                    }
                } label: {
                    Text(store.selectedModel.isEmpty ? "选模型" : store.selectedModel)
                        .font(.caption).lineLimit(1)
                }
                .modifier(GlassPillModifier())

                TextField("说点什么…", text: $input, axis: .vertical)
                    .lineLimit(1...4)
                    .textFieldStyle(.plain)
                    .modifier(GlassPillModifier())

                Button("发送") {
                    store.send(input, conversationID: conversationID)
                    input = ""
                }
                .disabled(input.trimmingCharacters(in: .whitespaces).isEmpty || store.isStreaming)
                .modifier(GlassButtonModifier())
            }
            .padding(8)
        }
        .navigationTitle(conversation?.title ?? "对话")
        .navigationBarTitleDisplayMode(.inline)
    }
}
struct GlassPillModifier: ViewModifier {
    func body(content: Content) -> some View {
        if #available(iOS 26.0, *) {
            content
                .padding(.horizontal, 12)
                .padding(.vertical, 8)
                .glassEffect(.regular.interactive(), in: Capsule())
        } else {
            content
                .padding(.horizontal, 12)
                .padding(.vertical, 8)
                .background(Color(.systemGray6), in: Capsule())
        }
    }
}
struct GlassButtonModifier: ViewModifier {
    func body(content: Content) -> some View {
        if #available(iOS 26.0, *) {
            content.buttonStyle(.glassProminent)
        } else {
            content.buttonStyle(.borderedProminent)
        }
    }
}
struct MessageRow: View {
    let message: ChatMessage
    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            if let r = message.reasoning, !r.isEmpty {
                Text(r).font(.caption).foregroundStyle(.secondary)
                    .padding(8).background(Color.gray.opacity(0.1)).cornerRadius(8)
            }
            Text(message.content)
                .padding(10)
                .background(message.role == "user"
                            ? Color.accentColor.opacity(0.18)
                            : Color.gray.opacity(0.15))
                .cornerRadius(12)
            if let m = message.modelName {
                Text(m).font(.caption2).foregroundStyle(.tertiary)
            }
        }
        .frame(maxWidth: .infinity, alignment: message.role == "user" ? .trailing : .leading)
    }
}
