import SwiftUI
import UIKit
import PhotosUI
import UniformTypeIdentifiers
import PDFKit

struct ChatView: View {
    @EnvironmentObject var store: ChatStore
    @Environment(\.colorScheme) private var colorScheme
    let conversationID: UUID
    @Binding var path: [UUID]
    @State private var input = ""
    @State private var didAutoPicker = false
    @State private var activeSheet: ActiveSheet?
    @State private var pendingAttachments: [ChatAttachment] = []
    @State private var showPhotoPicker = false
    @State private var showFileImporter = false
    @State private var showCamera = false
    @State private var showAttachPanel = false
    @State private var inputHidden = false
    @State private var photoItem: PhotosPickerItem?
    @State private var editMessage: ChatMessage?
    @State private var editText = ""
    @FocusState private var inputFocused: Bool
    @AppStorage("autoReadReplies") private var autoRead = false

    private var conversation: Conversation? {
        store.conversations.first { $0.id == conversationID }
    }

    private enum ActiveSheet: Identifiable {
        case model
        case sideQuestion
        case share(URL)
        case conversationPrompt
        case conversationInfo
        var id: String {
            switch self {
            case .model: return "model"
            case .sideQuestion: return "side"
            case .share(let url): return url.absoluteString
            case .conversationPrompt: return "conversationPrompt"
            case .conversationInfo: return "conversationInfo"
            }
        }
    }

    var body: some View {
        ZStack(alignment: .bottom) {
            ScrollViewReader { proxy in
                ScrollView {
                    LazyVStack(alignment: .leading, spacing: 10) {
                        ForEach(conversation?.messages ?? []) { msg in
                            MessageRow(message: msg, avatarBase64: conversation?.avatarBase64, onEditResend: { m in
                                editText = m.content
                                editMessage = m
                            }).id(msg.id)
                        }
                        if store.isStreaming {
                            MessageRow(message: ChatMessage(
                                role: "assistant",
                                content: store.streamingText.isEmpty ? "…" : store.streamingText,
                                reasoning: store.streamingReasoning.isEmpty ? nil : store.streamingReasoning
                            ), avatarBase64: conversation?.avatarBase64)
                            .id("streaming")
                        }
                        if let err = store.lastError {
                            HStack(alignment: .firstTextBaseline, spacing: 0) {
                                Text("system：")
                                    .foregroundStyle(.red)
                                    .fontWeight(.semibold)
                                Text(err)
                                    .foregroundStyle(.red)
                            }
                            .font(.caption)
                            .padding(.horizontal, 10)
                            .padding(.vertical, 6)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .background(Color.red.opacity(0.08), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                            .id("error")
                        }
                        if !store.isStreaming, let last = conversation?.messages.last, last.role == "assistant" {
                            Button {
                                store.regenerate(conversationID: conversationID)
                            } label: {
                                Label("重新生成", systemImage: "arrow.clockwise")
                                    .font(.caption)
                                    .foregroundStyle(.secondary)
                            }
                            .buttonStyle(.plain)
                            .padding(.leading, 4)
                        }
                        Color.clear
                            .frame(height: 1)
                            .id("bottom")
                    }
                    .padding()
                    .padding(.bottom, 150)
                }
                .modifier(NoTopScrollEdgeEffect())
                .scrollDismissesKeyboard(.immediately)
                .simultaneousGesture(
                    DragGesture(minimumDistance: 12)
                        .onChanged { value in
                            if abs(value.translation.height) > 10 {
                                inputFocused = false
                                hideInput()
                            }
                        }
                )
                .onTapGesture {
                    showInput()
                    withAnimation { proxy.scrollTo("bottom", anchor: .bottom) }
                }
                .onAppear {
                    DispatchQueue.main.async {
                        proxy.scrollTo("bottom", anchor: .bottom)
                    }
                }
                .onChange(of: conversation?.messages.count ?? 0) { _, _ in
                    withAnimation { proxy.scrollTo("bottom", anchor: .bottom) }
                    if autoRead, let last = conversation?.messages.last, last.role == "assistant" {
                        SpeechReader.shared.speak(last.content)
                    }
                }
                .onChange(of: store.streamingText) { _, _ in
                    proxy.scrollTo("bottom", anchor: .bottom)
                }
                .onChange(of: store.lastError) { _, err in
                    if err != nil {
                        withAnimation { proxy.scrollTo("bottom", anchor: .bottom) }
                    }
                }
            }
            VStack(spacing: 6) {
                if store.pendingSends.contains(where: { $0.conversationID == conversationID }) {
                    Text("已插话，等当前回复结束后接着发")
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                }
                if !pendingAttachments.isEmpty {
                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack(spacing: 6) {
                            ForEach(pendingAttachments) { att in
                                HStack(spacing: 4) {
                                    if att.mimeType.hasPrefix("image/"),
                                       let data = Data(base64Encoded: att.base64),
                                       let ui = UIImage(data: data) {
                                        Image(uiImage: ui)
                                            .resizable()
                                            .scaledToFill()
                                            .frame(width: 28, height: 28)
                                            .clipShape(RoundedRectangle(cornerRadius: 7, style: .continuous))
                                    } else {
                                        Image(systemName: "paperclip").font(.caption2)
                                    }
                                    Text(att.name).font(.caption2).lineLimit(1)
                                    Button {
                                        pendingAttachments.removeAll { $0.id == att.id }
                                    } label: {
                                        Image(systemName: "xmark.circle.fill").font(.caption2)
                                    }
                                    .buttonStyle(.plain)
                                }
                                .padding(.horizontal, 8).padding(.vertical, 4)
                                .background(Color(.systemGray6), in: Capsule())
                            }
                        }
                    }
                }
                HStack(spacing: 8) {
                    Button {
                        UIImpactFeedbackGenerator(style: .light).impactOccurred()
                        withAnimation(.interpolatingSpring(stiffness: 280, damping: 20)) {
                            showAttachPanel = true
                        }
                    } label: {
                        Image(systemName: "plus")
                            .font(.system(size: 20, weight: .medium))
                            .frame(width: 34, height: 34)
                            .foregroundStyle(.primary)
                    }
                    .buttonStyle(.plain)
                    .simultaneousGesture(DragGesture(minimumDistance: 8).onEnded { value in
                        if value.translation.height < -30 {
                            UIImpactFeedbackGenerator(style: .light).impactOccurred()
                            withAnimation(.interpolatingSpring(stiffness: 280, damping: 20)) {
                                showAttachPanel = true
                            }
                        }
                    })

                    TextField("发消息", text: $input, axis: .vertical)
                        .lineLimit(1...4)
                        .textFieldStyle(.plain)
                        .focused($inputFocused)

                    if store.isStreaming {
                        Button {
                            store.stopStreaming()
                        } label: {
                            Image(systemName: "stop.fill")
                                .font(.system(size: 13, weight: .bold))
                                .foregroundStyle(.primary)
                                .frame(width: 32, height: 32)
                                .background(Color(.systemGray5), in: Circle())
                        }
                        .buttonStyle(.plain)
                    }
                    Button {
                        store.send(input, conversationID: conversationID, attachments: pendingAttachments)
                        input = ""
                        pendingAttachments = []
                    } label: {
                        Image(systemName: "arrow.up")
                            .font(.system(size: 18, weight: .bold))
                            .foregroundStyle(Color.black)
                            .frame(width: 36, height: 36)
                            .background(Color.white, in: Circle())
                    }
                    .disabled(input.trimmingCharacters(in: .whitespaces).isEmpty && pendingAttachments.isEmpty)
                    .opacity(input.trimmingCharacters(in: .whitespaces).isEmpty && pendingAttachments.isEmpty ? 0.4 : 1)
                }
                .padding(.horizontal, 6)
                .padding(.vertical, 4)
                .modifier(GlassPillModifier())
            }
            .padding(.horizontal, 8)
            .padding(.top, 4)
            .padding(.bottom, 2)
            .offset(y: inputHidden ? 200 : 0)
            .opacity(inputHidden ? 0 : 1)
            .allowsHitTesting(!inputHidden)
            .onChange(of: store.deepThinking) { _, _ in
                store.persist()
                store.syncSettings()
            }
            .onChange(of: store.webSearch) { _, _ in
                store.persist()
                store.syncSettings()
            }
        }
        .background(AppTheme.background(colorScheme).ignoresSafeArea())
        .animation(.spring(response: 0.3, dampingFraction: 0.86), value: inputHidden)
        .overlay {
            ZStack(alignment: .bottom) {
                if showAttachPanel {
                    Color.black.opacity(0.3)
                        .ignoresSafeArea()
                        .onTapGesture {
                            withAnimation(.interpolatingSpring(stiffness: 300, damping: 22)) {
                                showAttachPanel = false
                            }
                        }
                        .transition(.opacity)
                }
                AttachmentPanel(
                        onPhoto: {
                            withAnimation { showAttachPanel = false }
                            DispatchQueue.main.asyncAfter(deadline: .now() + 0.35) { showPhotoPicker = true }
                        },
                        onPickRecent: { image in
                            if let jpeg = downscale(image).jpegData(compressionQuality: 0.8) {
                                pendingAttachments.append(ChatAttachment(name: "photo.jpg", mimeType: "image/jpeg", base64: jpeg.base64EncodedString()))
                                UIImpactFeedbackGenerator(style: .light).impactOccurred()
                            }
                            withAnimation(.interpolatingSpring(stiffness: 300, damping: 22)) {
                                showAttachPanel = false
                            }
                        },
                        onCamera: {
                            withAnimation { showAttachPanel = false }
                            DispatchQueue.main.asyncAfter(deadline: .now() + 0.35) { showCamera = true }
                        },
                        onFile: {
                            withAnimation { showAttachPanel = false }
                            DispatchQueue.main.asyncAfter(deadline: .now() + 0.35) { showFileImporter = true }
                        },
                        onConnector: {
                            withAnimation { showAttachPanel = false }
                            store.lastError = "连接器暂不支持"
                        },
                        onMention: {
                            withAnimation { showAttachPanel = false }
                            DispatchQueue.main.asyncAfter(deadline: .now() + 0.35) { showFileImporter = true }
                        },
                        onSideQuestion: {
                            withAnimation { showAttachPanel = false }
                            DispatchQueue.main.asyncAfter(deadline: .now() + 0.35) { activeSheet = .sideQuestion }
                        },
                        onScheduled: {
                            withAnimation { showAttachPanel = false }
                            store.lastError = "定时任务暂不支持"
                        },
                        onDismiss: {
                            withAnimation(.interpolatingSpring(stiffness: 300, damping: 22)) {
                                showAttachPanel = false
                            }
                        }
                )
                .offset(y: showAttachPanel ? 0 : 460)
                .scaleEffect(showAttachPanel ? 1 : 0.94, anchor: .bottom)
                .opacity(showAttachPanel ? 1 : 0)
                .allowsHitTesting(showAttachPanel)
            }
            .ignoresSafeArea(edges: .bottom)
            .zIndex(10)
        }
        .animation(.interpolatingSpring(stiffness: 280, damping: 20), value: showAttachPanel)
        .navigationBarTitleDisplayMode(.inline)
        .toolbarBackground(.hidden, for: .navigationBar)
        .toolbar {
            ToolbarItem(placement: .principal) {
                HStack(spacing: 8) {
                    Button {
                        activeSheet = .conversationInfo
                    } label: {
                        HStack(spacing: 6) {
                            ConversationAvatarView(base64: conversation?.avatarBase64, size: 22)
                            VStack(alignment: .leading, spacing: 1) {
                                Text(conversation?.title ?? "对话")
                                    .font(.headline)
                                    .lineLimit(1)
                                Text("内容由 AI 生成")
                                    .font(.system(size: 10))
                                    .foregroundStyle(.secondary)
                            }
                        }
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                }
                .modifier(HeaderGlassModifier())
            }
            ToolbarItem(placement: .topBarTrailing) {
                Menu {
                    Button {
                        activeSheet = .model
                    } label: {
                        Label("模型：\(store.selectedModel.isEmpty ? "未选择" : store.displayName(for: store.selectedModel))", systemImage: "cpu")
                    }
                    Button {
                        activeSheet = .sideQuestion
                    } label: {
                        Label("旁支提问", systemImage: "arrow.triangle.branch")
                    }
                    Button {
                        activeSheet = .conversationPrompt
                    } label: {
                        Label("本条对话 System Prompt", systemImage: "text.quote")
                    }
                    Button {
                        let c = store.newConversation()
                        path = [c.id]
                    } label: {
                        Label("开始新的一段", systemImage: "arrow.clockwise")
                    }
                    Toggle(isOn: $autoRead) {
                        Label("自动朗读回复", systemImage: "speaker.wave.2")
                    }
                    Button {
                        exportMarkdown()
                    } label: {
                        Label("导出为 Markdown", systemImage: "doc.text")
                    }
                    Button {
                        UIPasteboard.general.string = markdownText()
                    } label: {
                        Label("复制整段对话", systemImage: "doc.on.doc")
                    }
                } label: {
                    Image(systemName: "ellipsis")
                }
            }
        }
        .photosPicker(isPresented: $showPhotoPicker, selection: $photoItem, matching: .images)
        .onChange(of: photoItem) { _, item in
            guard let item else { return }
            Task { @MainActor in
                await loadPhoto(item)
            }
        }
        .fullScreenCover(isPresented: $showCamera) {
            CameraPicker { image in
                if let jpeg = downscale(image).jpegData(compressionQuality: 0.8) {
                    pendingAttachments.append(ChatAttachment(name: "camera.jpg", mimeType: "image/jpeg", base64: jpeg.base64EncodedString()))
                }
            }
            .ignoresSafeArea()
        }
        .fileImporter(isPresented: $showFileImporter, allowedContentTypes: [.item], allowsMultipleSelection: true) { result in
            handleFileImport(result)
        }
        .onAppear {
            if !didAutoPicker, conversation?.messages.isEmpty == true {
                didAutoPicker = true
                activeSheet = .model
            }
        }
        .onDisappear {
            SpeechReader.shared.stop()
        }
        .alert("编辑并重新发送", isPresented: Binding(
            get: { editMessage != nil },
            set: { if !$0 { editMessage = nil } }
        )) {
            TextField("消息内容", text: $editText)
            Button("取消", role: .cancel) { editMessage = nil }
            Button("发送") {
                if let m = editMessage, !editText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                    store.editAndResend(conversationID: conversationID, messageID: m.id, newText: editText)
                }
                editMessage = nil
            }
        }
        .sheet(item: $activeSheet) { sheet in
            switch sheet {
            case .model:
                NavigationStack {
                    ModelPickerView()
                        .toolbar {
                            ToolbarItem(placement: .confirmationAction) {
                                Button("完成") { activeSheet = nil }
                            }
                        }
                }
            case .sideQuestion:
                SideQuestionView(conversationID: conversationID)
            case .share(let url):
                ActivityView(items: [url])
            case .conversationPrompt:
                NavigationStack {
                    ConversationSystemPromptView(conversationID: conversationID)
                        .toolbar {
                            ToolbarItem(placement: .cancellationAction) {
                                Button("关闭") { activeSheet = nil }
                            }
                        }
                }
            case .conversationInfo:
                ConversationInfoSheet(conversationID: conversationID) {
                    path = []
                    activeSheet = nil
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

    private func downscale(_ image: UIImage) -> UIImage {
        let maxSide: CGFloat = 1024
        let size = image.size
        guard size.width > 0, size.height > 0 else { return image }
        let scale = min(1, maxSide / max(size.width, size.height))
        if scale >= 1 { return image }
        let newSize = CGSize(width: size.width * scale, height: size.height * scale)
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        return UIGraphicsImageRenderer(size: newSize, format: format).image { _ in
            image.draw(in: CGRect(origin: .zero, size: newSize))
        }
    }

    @MainActor
    private func loadPhoto(_ item: PhotosPickerItem) async {
        guard let data = try? await item.loadTransferable(type: Data.self),
              let ui = UIImage(data: data),
              let jpeg = downscale(ui).jpegData(compressionQuality: 0.8) else { return }
        let att = ChatAttachment(name: "photo.jpg", mimeType: "image/jpeg", base64: jpeg.base64EncodedString())
        pendingAttachments.append(att)
        photoItem = nil
    }

    private func handleFileImport(_ result: Result<[URL], Error>) {
        switch result {
        case .success(let urls):
            for url in urls {
                let scoped = url.startAccessingSecurityScopedResource()
                defer { if scoped { url.stopAccessingSecurityScopedResource() } }
                let name = url.lastPathComponent
                let ext = url.pathExtension.lowercased()
                if ["png", "jpg", "jpeg", "heic", "webp", "gif"].contains(ext) {
                    if let data = try? Data(contentsOf: url),
                       let ui = UIImage(data: data),
                       let jpeg = downscale(ui).jpegData(compressionQuality: 0.8) {
                        pendingAttachments.append(ChatAttachment(name: name, mimeType: "image/jpeg", base64: jpeg.base64EncodedString()))
                    }
                } else if ext == "pdf" {
                    if let doc = PDFDocument(url: url), let text = doc.string, !text.isEmpty {
                        input += (input.isEmpty ? "" : "\n") + text
                    } else {
                        store.lastError = "无法读取 PDF 文字"
                    }
                } else if let text = try? String(contentsOf: url, encoding: .utf8) {
                    input += (input.isEmpty ? "" : "\n") + text
                } else {
                    store.lastError = "不支持的文件类型：\(name)"
                }
            }
        case .failure(let e):
            store.lastError = "读取文件失败：\(e.localizedDescription)"
        }
    }

    private func markdownText() -> String {
        guard let conv = conversation else { return "" }
        var lines: [String] = ["# \(conv.title)", ""]
        for m in conv.messages {
            if m.role == "user" {
                lines.append("**用户：**")
                lines.append(m.content)
            } else if m.role == "assistant" {
                lines.append("**AI：**")
                lines.append(m.content)
            }
            lines.append("")
        }
        return lines.joined(separator: "\n")
    }

    private func exportMarkdown() {
        let md = markdownText()
        let rawTitle = conversation?.title ?? "对话"
        let safeTitle = rawTitle.replacingOccurrences(of: "/", with: "_").replacingOccurrences(of: ":", with: "_")
        let url = FileManager.default.temporaryDirectory.appendingPathComponent("\(safeTitle).md")
        do {
            try md.data(using: .utf8)?.write(to: url)
            activeSheet = .share(url)
        } catch {
            store.lastError = "导出失败：\(error.localizedDescription)"
        }
    }
}

struct ActivityView: UIViewControllerRepresentable {
    let items: [Any]
    func makeUIViewController(context: Context) -> UIActivityViewController {
        UIActivityViewController(activityItems: items, applicationActivities: nil)
    }
    func updateUIViewController(_ uiViewController: UIActivityViewController, context: Context) {}
}

struct NoTopScrollEdgeEffect: ViewModifier {
    func body(content: Content) -> some View {
        if #available(iOS 26.0, *) {
            content.scrollEdgeEffectHidden(true, for: .top)
        } else {
            content
        }
    }
}

struct HeaderGlassModifier: ViewModifier {
    func body(content: Content) -> some View {
        if #available(iOS 26.0, *) {
            content
                .padding(.horizontal, 12)
                .padding(.vertical, 5)
                .glassEffect(.regular.interactive(), in: Capsule())
        } else {
            content
        }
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
struct ToggleChip: View {
    let title: String
    let systemImage: String
    @Binding var isOn: Bool
    var body: some View {
        Button {
            isOn.toggle()
        } label: {
            Label(title, systemImage: systemImage)
                .font(.caption)
                .fontWeight(isOn ? .semibold : .regular)
                .foregroundStyle(isOn ? Color.accentColor : Color.primary)
        }
        .buttonStyle(.plain)
        .modifier(GlassPillModifier())
        .overlay(
            Capsule()
                .stroke(Color.accentColor, lineWidth: 1.5)
                .opacity(isOn ? 1 : 0)
        )
    }
}
struct MessageRow: View {
    let message: ChatMessage
    var avatarBase64: String? = nil
    var onEditResend: ((ChatMessage) -> Void)? = nil
    @AppStorage("showReasoning") private var showReasoning = false
    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            if let atts = message.attachments, !atts.isEmpty {
                HStack(spacing: 6) {
                    ForEach(atts) { a in
                        if a.mimeType.hasPrefix("image/"),
                           let data = Data(base64Encoded: a.base64),
                           let ui = UIImage(data: data) {
                            Image(uiImage: ui)
                                .resizable()
                                .scaledToFill()
                                .frame(width: 120, height: 120)
                                .clipShape(RoundedRectangle(cornerRadius: 20, style: .continuous))
                                .overlay(
                                    RoundedRectangle(cornerRadius: 20, style: .continuous)
                                        .stroke(Color.primary.opacity(0.08), lineWidth: 1)
                                )
                        } else {
                            HStack(spacing: 4) {
                                Image(systemName: "paperclip")
                                Text(a.name).lineLimit(1)
                            }
                            .font(.caption2)
                            .padding(.horizontal, 6).padding(.vertical, 3)
                            .background(Color.gray.opacity(0.12), in: Capsule())
                        }
                    }
                }
            }
            if showReasoning, let r = message.reasoning, !r.isEmpty {
                VStack(alignment: .leading, spacing: 4) {
                    HStack(spacing: 4) {
                        Image(systemName: "brain")
                        Text("思考过程")
                        Spacer()
                    }
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    MarkdownContentView(text: r)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
                .padding(10)
                .background(Color.gray.opacity(0.1), in: RoundedRectangle(cornerRadius: 16, style: .continuous))
            }
            if message.role == "user" {
                MarkdownContentView(text: message.content, fillWidth: false)
                    .foregroundStyle(Color.white)
                    .tint(Color.white)
                    .padding(.horizontal, 14)
                    .padding(.vertical, 10)
                    .background(Color(red: 0x4D / 255.0, green: 0x6B / 255.0, blue: 0xFB / 255.0))
                    .clipShape(RoundedRectangle(cornerRadius: 24, style: .continuous))
            } else {
                MarkdownContentView(text: message.content, fillWidth: true)
                    .foregroundStyle(Color.primary)
                    .padding(.horizontal, 2)
            }
            if let m = message.modelName {
                Text(m).font(.caption2).foregroundStyle(.tertiary)
            }
        }
        .frame(maxWidth: .infinity, alignment: message.role == "user" ? .trailing : .leading)
        .contextMenu {
            Button {
                UIPasteboard.general.string = message.content
            } label: {
                Label("复制", systemImage: "doc.on.doc")
            }
            if message.role == "user", let onEditResend {
                Button {
                    onEditResend(message)
                } label: {
                    Label("编辑重发", systemImage: "pencil")
                }
            }
        }
    }
}
