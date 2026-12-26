import SwiftUI
struct WatchRootView: View {
    @EnvironmentObject var store: ChatStore
    @State private var input = ""
    @State private var conversationID: UUID?
    @State private var showModelPicker = false
    private var conv: Conversation? {
        store.conversations.first { $0.id == conversationID }
    }
    var body: some View {
        VStack(spacing: 4) {
            ScrollViewReader { proxy in
                ScrollView {
                    LazyVStack(alignment: .leading, spacing: 8) {
                        ForEach(conv?.messages ?? []) { m in
                            VStack(alignment: .leading, spacing: 2) {
                                Text(m.role == "user" ? "我" : "AI")
                                    .font(.system(size: 10))
                                    .foregroundStyle(.secondary)
                                Text(m.content).font(.system(size: 14))
                            }
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .id(m.id)
                        }
                        if store.isStreaming {
                            Text(store.streamingText.isEmpty ? "…" : store.streamingText)
                                .font(.system(size: 14))
                                .id("streaming")
                        }
                    }
                }
                .onChange(of: conv?.messages.count ?? 0) { _, _ in
                    withAnimation { proxy.scrollTo("streaming", anchor: .bottom) }
                }
            }
            if let err = store.lastError {
                Text(err).font(.system(size: 10)).foregroundStyle(.red)
            }
            HStack(spacing: 4) {
                TextField("输入", text: $input).font(.system(size: 14))
                Button {
                    guard let id = conversationID else { return }
                    store.send(input, conversationID: id)
                    input = ""
                } label: {
                    Image(systemName: "arrow.up.circle.fill")
                }
                .buttonStyle(.plain)
                .disabled(input.isEmpty || store.isStreaming)
            }
            HStack(spacing: 4) {
                Button {
                    store.deepThinking.toggle()
                    store.persist()
                    store.syncSettings()
                } label: {
                    Text("深度思考").font(.system(size: 10))
                }
                .buttonStyle(.bordered)
                .tint(store.deepThinking ? .accentColor : .gray)

                Button {
                    store.webSearch.toggle()
                    store.persist()
                    store.syncSettings()
                } label: {
                    Text("联网搜索").font(.system(size: 10))
                }
                .buttonStyle(.bordered)
                .tint(store.webSearch ? .accentColor : .gray)
            }
        }
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Button {
                    showModelPicker = true
                } label: {
                    Image(systemName: "cpu")
                }
            }
        }
        .sheet(isPresented: $showModelPicker) {
            List {
                ForEach(store.providers) { p in
                    Section(header: Text(p.name)) {
                        ForEach(p.models, id: \.self) { m in
                            Button(m) {
                                store.selectedProviderID = p.id
                                store.selectedModel = m
                                store.persist()
                                store.syncSettings()
                                showModelPicker = false
                            }
                        }
                    }
                }
            }
        }
        .onAppear {
            if conversationID == nil {
                if let first = store.conversations.first {
                    conversationID = first.id
                } else {
                    conversationID = store.newConversation().id
                }
            }
        }
    }
}
