import SwiftUI
import UIKit

struct ChatView: View {
    @EnvironmentObject var store: ChatStore
    let conversationID: UUID
    @Binding var path: [UUID]
    @State private var input = ""
    @State private var didAutoPicker = false
    @State private var activeSheet: ActiveSheet?
    @AppStorage("autoReadReplies") private var autoRead = false

    private var conversation: Conversation? {
        store.conversations.first { $0.id == conversationID }
    }

    private enum ActiveSheet: Identifiable {
        case model
        case sideQuestion
        case share(URL)
        var id: String {
            switch self {
            case .model: return "model"
            case .sideQuestion: return "side"
            case .share(let url): return url.absoluteString
            }
        }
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
                    if autoRead, let last = conversation?.messages.last, last.role == "assistant" {
                        SpeechReader.shared.speak(last.content)
                    }
                }
            }
            if let err = store.lastError {
                Text(err).font(.caption).foregroundStyle(.red).padding(.horizontal)
            }
            Divider()
            VStack(spacing: 6) {
                HStack(spacing: 8) {
                    ToggleChip(title: "深度思考", systemImage: "brain", isOn: $store.deepThinking)
                    ToggleChip(title: "联网搜索", systemImage: "globe", isOn: $store.webSearch)
                    Spacer()
                }
                HStack(spacing: 8) {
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
            }
            .padding(.horizontal, 8)
            .padding(.vertical, 8)
            .onChange(of: store.deepThinking) { _, _ in
                store.persist()
                store.syncSettings()
            }
            .onChange(of: store.webSearch) { _, _ in
                store.persist()
                store.syncSettings()
            }
        }
        .navigationTitle(conversation?.title ?? "对话")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Menu {
                    Button {
                        activeSheet = .model
                    } label: {
                        Label("模型：\(store.selectedModel.isEmpty ? "未选择" : store.selectedModel)", systemImage: "cpu")
                    }
                    Button {
                        activeSheet = .sideQuestion
                    } label: {
                        Label("旁支提问", systemImage: "arrow.triangle.branch")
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
        .onAppear {
            if !didAutoPicker, conversation?.messages.isEmpty == true {
                didAutoPicker = true
                activeSheet = .model
            }
        }
        .onDisappear {
            SpeechReader.shared.stop()
        }
        .sheet(item: $activeSheet) { sheet in
            switch sheet {
            case .model:
                NavigationStack {
                    ModelPickerView()
                        .toolbar {
                            ToolbarItem(placement: .cancellationAction) {
                                Button("取消") { activeSheet = nil }
                            }
                        }
                }
            case .sideQuestion:
                SideQuestionView(conversationID: conversationID)
            case .share(let url):
                ActivityView(items: [url])
            }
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
    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            if let r = message.reasoning, !r.isEmpty {
                Text(r).font(.caption).foregroundStyle(.secondary)
                    .padding(8).background(Color.gray.opacity(0.1)).cornerRadius(12)
            }
            Text(message.content)
                .padding(10)
                .background(message.role == "user"
                            ? Color.accentColor.opacity(0.18)
                            : Color.gray.opacity(0.15))
                .cornerRadius(20)
            if let m = message.modelName {
                Text(m).font(.caption2).foregroundStyle(.tertiary)
            }
        }
        .frame(maxWidth: .infinity, alignment: message.role == "user" ? .trailing : .leading)
    }
}
