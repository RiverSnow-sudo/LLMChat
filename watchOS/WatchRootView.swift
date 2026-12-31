import SwiftUI
import PhotosUI
struct WatchRootView: View {
    @EnvironmentObject var store: ChatStore
    @State private var input = ""
    @State private var conversationID: UUID?
    @State private var showModelPicker = false
    @State private var photoItem: PhotosPickerItem?
    @State private var pendingAttachments: [ChatAttachment] = []
    @FocusState private var inputFocused: Bool
    @State private var inputHidden = false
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
                                    .font(.system(size: 11))
                                    .foregroundStyle(.secondary)
                                MarkdownContentView(text: m.content)
                                    .font(.system(size: 17))
                                    .lineSpacing(2)
                            }
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .id(m.id)
                        }
                        if store.isStreaming {
                            MarkdownContentView(text: store.streamingText.isEmpty ? "…" : store.streamingText)
                                .font(.system(size: 17))
                                .lineSpacing(2)
                                .id("streaming")
                        }
                    }
                }
                .simultaneousGesture(
                    DragGesture(minimumDistance: 8)
                        .onChanged { value in
                            if abs(value.translation.height) > 6 {
                                inputFocused = false
                                hideInput()
                            }
                        }
                )
                .onTapGesture {
                    showInput()
                }
                .onChange(of: conv?.messages.count ?? 0) { _, _ in
                    withAnimation { proxy.scrollTo("streaming", anchor: .bottom) }
                }
            }
            if let err = store.lastError {
                Text(err).font(.system(size: 10)).foregroundStyle(.red)
            }
            if !inputHidden {
                VStack(spacing: 4) {
                    if !pendingAttachments.isEmpty {
                        HStack(spacing: 4) {
                            Image(systemName: "photo").font(.system(size: 10))
                            Text("已选 \(pendingAttachments.count) 张照片").font(.system(size: 10))
                            Button {
                                pendingAttachments = []
                            } label: {
                                Image(systemName: "xmark.circle.fill").font(.system(size: 10))
                            }
                            .buttonStyle(.plain)
                        }
                    }
                    HStack(spacing: 4) {
                        PhotosPicker(selection: $photoItem, matching: .images) {
                            Image(systemName: "photo.on.rectangle").font(.system(size: 14))
                        }
                        .buttonStyle(.plain)
                        TextField("输入", text: $input)
                            .font(.system(size: 16))
                            .focused($inputFocused)
                            .background {
                                Button {
                                    inputFocused = true
                                } label: {
                                    Color.clear.frame(width: 1, height: 1)
                                }
                                .buttonStyle(.plain)
                                .modifier(PrimaryActionShortcut())
                                .accessibilityHidden(true)
                            }
                        Button {
                            guard let id = conversationID else { return }
                            store.send(input, conversationID: id, attachments: pendingAttachments)
                            input = ""
                            pendingAttachments = []
                        } label: {
                            Image(systemName: "arrow.up.circle.fill")
                        }
                        .buttonStyle(.plain)
                        .disabled((input.isEmpty && pendingAttachments.isEmpty) || store.isStreaming)
                    }
                    HStack(spacing: 6) {
                        Button {
                            store.deepThinking.toggle()
                            store.persist()
                            store.syncSettings()
                        } label: {
                            Text("深度思考")
                                .font(.system(size: 10, weight: .medium))
                                .foregroundStyle(store.deepThinking ? Color.white : Color.secondary)
                                .padding(.horizontal, 8)
                                .padding(.vertical, 3)
                                .background(
                                    Capsule().fill(store.deepThinking ? Color.accentColor : Color.gray.opacity(0.25))
                                )
                        }
                        .buttonStyle(.plain)

                        Button {
                            store.webSearch.toggle()
                            store.persist()
                            store.syncSettings()
                        } label: {
                            Text("联网搜索")
                                .font(.system(size: 10, weight: .medium))
                                .foregroundStyle(store.webSearch ? Color.white : Color.secondary)
                                .padding(.horizontal, 8)
                                .padding(.vertical, 3)
                                .background(
                                    Capsule().fill(store.webSearch ? Color.accentColor : Color.gray.opacity(0.25))
                                )
                        }
                        .buttonStyle(.plain)
                    }
                }
                .transition(.move(edge: .bottom).combined(with: .opacity))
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
        .onChange(of: photoItem) { _, item in
            guard let item else { return }
            Task { @MainActor in
                guard let data = try? await item.loadTransferable(type: Data.self),
                      let processed = AttachmentProcessor.jpegBase64(from: data) else { return }
                pendingAttachments.append(ChatAttachment(name: "photo.jpg", mimeType: processed.mime, base64: processed.base64))
                photoItem = nil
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

    private func hideInput() {
        if !inputHidden {
            withAnimation(.spring(response: 0.3, dampingFraction: 0.86)) { inputHidden = true }
        }
    }

    private func showInput() {
        if inputHidden {
            withAnimation(.spring(response: 0.3, dampingFraction: 0.86)) { inputHidden = false }
        }
    }
}

struct PrimaryActionShortcut: ViewModifier {
    func body(content: Content) -> some View {
        if #available(watchOS 11.0, *) {
            content.handGestureShortcut(.primaryAction)
        } else {
            content
        }
    }
}
