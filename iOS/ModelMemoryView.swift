import SwiftUI

struct ModelMemoryView: View {
    @EnvironmentObject var store: ChatStore
    @Environment(\.colorScheme) private var colorScheme
    @State private var currentText = ""

    private var currentModel: String { store.selectedModel }
    private var otherModels: [String] {
        store.modelMemories.keys
            .filter { $0 != currentModel && !(store.modelMemories[$0] ?? "").trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }
            .sorted()
    }

    var body: some View {
        Form {
            Section {
                Toggle("自动记住对话中的信息", isOn: $store.autoMemory)
            } footer: {
                Text("开启后，每轮回复完成会额外请求一次模型来更新记忆，会多消耗少量 token。")
            }

            Section {
                if currentModel.isEmpty {
                    Text("还没有选择模型").foregroundStyle(.secondary)
                } else {
                    TextEditor(text: $currentText)
                        .frame(minHeight: 200)
                    Button("保存当前模型的记忆") {
                        store.setModelMemory(currentModel, memory: currentText)
                    }
                    .disabled(currentText.trimmingCharacters(in: .whitespacesAndNewlines) == store.modelMemory(for: currentModel))
                }
            } header: {
                Text(currentModel.isEmpty ? "当前模型的记忆" : "\(currentModel) 的记忆")
            } footer: {
                Text("每个模型各自一份记忆，互不共享；这些内容只会在使用这个模型时作为系统消息发给它。")
            }

            if !otherModels.isEmpty {
                Section("其他模型的记忆") {
                    ForEach(otherModels, id: \.self) { model in
                        NavigationLink {
                            ModelMemoryEditView(model: model)
                        } label: {
                            VStack(alignment: .leading, spacing: 2) {
                                Text(model)
                                Text(store.modelMemory(for: model))
                                    .font(.caption)
                                    .foregroundStyle(.secondary)
                                    .lineLimit(1)
                            }
                        }
                    }
                    .onDelete { idx in
                        for i in idx {
                            store.setModelMemory(otherModels[i], memory: "")
                        }
                    }
                }
            }
        }
        .scrollDismissesKeyboard(.immediately)
        .captureColorSchemeBackground()
        .navigationTitle("模型记忆")
        .navigationBarTitleDisplayMode(.inline)
        .onAppear {
            currentText = store.modelMemory(for: currentModel)
        }
        .onChange(of: store.selectedModel) { _, newModel in
            currentText = store.modelMemory(for: newModel)
        }
        .onChange(of: store.autoMemory) { _, _ in
            store.persist()
            store.syncSettings()
        }
    }
}

struct ModelMemoryEditView: View {
    @EnvironmentObject var store: ChatStore
    @Environment(\.colorScheme) private var colorScheme
    let model: String
    @State private var text = ""

    var body: some View {
        Form {
            Section {
                TextEditor(text: $text)
                    .frame(minHeight: 200)
            } footer: {
                Text("这些内容只会在使用 \(model) 时作为系统消息发给它，其他模型看不到。")
            }
            Section {
                Button("保存") {
                    store.setModelMemory(model, memory: text)
                }
                Button("清空这个模型的记忆", role: .destructive) {
                    store.setModelMemory(model, memory: "")
                    text = ""
                }
            }
        }
        .scrollDismissesKeyboard(.immediately)
        .captureColorSchemeBackground()
        .navigationTitle(model)
        .navigationBarTitleDisplayMode(.inline)
        .onAppear {
            text = store.modelMemory(for: model)
        }
    }
}
