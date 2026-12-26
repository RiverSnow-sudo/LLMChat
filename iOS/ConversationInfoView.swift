import SwiftUI
import PhotosUI
import UIKit

struct ConversationInfoSheet: View {
    @EnvironmentObject var store: ChatStore
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.dismiss) private var dismiss
    let conversationID: UUID
    var onDeleted: (() -> Void)? = nil
    @State private var name = ""
    @State private var avatarItem: PhotosPickerItem?

    private var conversation: Conversation? {
        store.conversations.first { $0.id == conversationID }
    }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    VStack(spacing: 8) {
                        PhotosPicker(selection: $avatarItem, matching: .images) {
                            ConversationAvatarView(base64: conversation?.avatarBase64, size: 84)
                                .overlay(alignment: .bottomTrailing) {
                                    Image(systemName: "camera.fill")
                                        .font(.system(size: 11, weight: .semibold))
                                        .foregroundStyle(.white)
                                        .frame(width: 26, height: 26)
                                        .background(Color.accentColor, in: Circle())
                                        .overlay(Circle().stroke(Color(.systemBackground), lineWidth: 2))
                                }
                        }
                        .buttonStyle(.plain)
                        if conversation?.avatarBase64 != nil {
                            Button("恢复默认头像") {
                                store.setConversationAvatar(conversationID, base64: nil)
                            }
                            .font(.caption)
                        }
                        Text(name.isEmpty ? "对话" : name).font(.headline)
                    }
                    .frame(maxWidth: .infinity)
                    .listRowBackground(Color.clear)
                }

                Section {
                    HStack {
                        Label("名字", systemImage: "textformat")
                        Spacer()
                        TextField("名称", text: $name)
                            .multilineTextAlignment(.trailing)
                            .onChange(of: name) { _, newValue in
                                let trimmed = newValue.trimmingCharacters(in: .whitespacesAndNewlines)
                                if !trimmed.isEmpty, conversation?.title != trimmed {
                                    store.renameConversation(conversationID, title: trimmed)
                                }
                            }
                    }
                    NavigationLink {
                        ConversationSystemPromptView(conversationID: conversationID)
                    } label: {
                        HStack {
                            Label("工作说明", systemImage: "doc.text")
                            Spacer()
                            Text(conversation?.systemPrompt.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty == false ? "已填写" : "未填写")
                                .foregroundStyle(.secondary)
                        }
                    }
                }

                Section("工作方式") {
                    NavigationLink {
                        ModelPickerView()
                    } label: {
                        HStack {
                            Label("模型", systemImage: "cpu")
                            Spacer()
                            Text(store.selectedModel.isEmpty ? "未选择" : store.displayName(for: store.selectedModel))
                                .foregroundStyle(.secondary)
                                .lineLimit(1)
                        }
                    }
                    Toggle(isOn: $store.deepThinking) {
                        Label("深度思考", systemImage: "brain")
                    }
                    Toggle(isOn: $store.webSearch) {
                        Label("联网搜索", systemImage: "globe")
                    }
                }

                Section {
                    Button {
                        duplicateConversation()
                    } label: {
                        Label("复制一份", systemImage: "doc.on.doc")
                    }
                }

                Section {
                    Button(role: .destructive) {
                        store.deleteConversation(conversationID)
                        dismiss()
                        onDeleted?()
                    } label: {
                        Label("删除这条对话", systemImage: "trash")
                    }
                }
            }
            .scrollDismissesKeyboard(.immediately)
            .captureColorSchemeBackground()
            .navigationTitle("对话信息")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("关闭") { dismiss() }
                }
            }
            .onAppear {
                name = conversation?.title ?? ""
            }
            .onChange(of: avatarItem) { _, item in
                guard let item else { return }
                Task { @MainActor in
                    await loadAvatar(item)
                }
            }
            .onChange(of: store.deepThinking) { _, _ in
                store.persist()
                store.syncSettings()
            }
            .onChange(of: store.webSearch) { _, _ in
                store.persist()
                store.syncSettings()
            }
        }
    }

    @MainActor
    private func loadAvatar(_ item: PhotosPickerItem) async {
        guard let data = try? await item.loadTransferable(type: Data.self),
              let ui = UIImage(data: data),
              let jpeg = downscale(ui, maxSide: 256).jpegData(compressionQuality: 0.8) else {
            avatarItem = nil
            return
        }
        store.setConversationAvatar(conversationID, base64: jpeg.base64EncodedString())
        avatarItem = nil
    }

    private func downscale(_ image: UIImage, maxSide: CGFloat) -> UIImage {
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

    private func duplicateConversation() {
        guard let c = conversation else { return }
        let copy = Conversation(title: c.title + " 副本",
                                messages: c.messages,
                                updatedAt: Date(),
                                isPinned: c.isPinned,
                                systemPrompt: c.systemPrompt,
                                avatarBase64: c.avatarBase64)
        store.conversations.insert(copy, at: 0)
        store.persistAndSync()
    }
}
