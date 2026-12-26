import SwiftUI
struct ModelPickerView: View {
    @EnvironmentObject var store: ChatStore
    @Environment(\.dismiss) private var dismiss
    @Environment(\.colorScheme) private var colorScheme
    @State private var editingModel: String?
    @State private var aliasText = ""

    private let levels: [(String, String)] = [("off", "Off"), ("low", "Low"), ("high", "High"), ("max", "Max")]

    var body: some View {
        List {
            if store.providers.isEmpty {
                Text("请先在设置里添加服务商并填写 API Key")
                    .foregroundStyle(.secondary)
            }
            ForEach(store.providers) { p in
                Section(p.authStyle == .deepseekAccount ? "DeepSeek 账号" : p.name) {
                    if p.models.isEmpty {
                        Text("暂无模型，请在设置里获取或手动填写")
                            .font(.caption).foregroundStyle(.secondary)
                    }
                    ForEach(p.models, id: \.self) { m in
                        let selected = store.selectedProviderID == p.id && store.selectedModel == m
                        VStack(alignment: .leading, spacing: 12) {
                            Button {
                                store.selectedProviderID = p.id
                                store.selectedModel = m
                                store.persist()
                                store.syncSettings()
                            } label: {
                                HStack(spacing: 8) {
                                    VStack(alignment: .leading, spacing: 2) {
                                        Text(store.displayName(for: m))
                                            .font(.system(size: 21, weight: .semibold))
                                        if store.displayName(for: m) != m {
                                            Text(m)
                                                .font(.caption)
                                                .foregroundStyle(.secondary)
                                        }
                                    }
                                    Spacer()
                                    if selected {
                                        Image(systemName: "checkmark")
                                            .font(.headline.weight(.bold))
                                    }
                                }
                                .contentShape(Rectangle())
                            }
                            .buttonStyle(.plain)
                            .foregroundStyle(.primary)

                            if selected {
                                HStack(spacing: 8) {
                                    Text("推理")
                                        .font(.subheadline)
                                        .foregroundStyle(.secondary)
                                    ForEach(levels, id: \.0) { pair in
                                        let key = pair.0
                                        let label = pair.1
                                        let active = store.reasoningEffort(for: m) == key
                                        Button {
                                            store.setModelReasoning(m, level: key)
                                            if m == store.selectedModel {
                                                store.deepThinking = key != "off"
                                                store.persist()
                                                store.syncSettings()
                                            }
                                        } label: {
                                            Text(label)
                                                .font(.system(size: 16, weight: active ? .bold : .regular))
                                                .foregroundStyle(active
                                                    ? (colorScheme == .dark ? Color.black : Color.white)
                                                    : Color.primary)
                                                .padding(.horizontal, 16)
                                                .padding(.vertical, 8)
                                                .background(active
                                                    ? (colorScheme == .dark ? Color.white : Color.black)
                                                    : Color(.secondarySystemBackground),
                                                    in: Capsule())
                                        }
                                        .buttonStyle(.plain)
                                    }
                                    Spacer(minLength: 0)
                                }
                            }
                        }
                        .padding(.vertical, 6)
                        .contextMenu {
                            Button {
                                aliasText = store.modelAliases[m] ?? ""
                                editingModel = m
                            } label: {
                                Label("自定义名称", systemImage: "pencil")
                            }
                            Button {
                                store.setModelReasoning(m, level: "high")
                            } label: {
                                Label("重置推理强度", systemImage: "arrow.counterclockwise")
                            }
                        }
                    }
                }
            }
        }
        .captureColorSchemeBackground()
        .navigationTitle("模型")
        .alert("自定义模型名称", isPresented: Binding(
            get: { editingModel != nil },
            set: { if !$0 { editingModel = nil } }
        )) {
            TextField("显示名称，留空恢复原名", text: $aliasText)
            Button("取消", role: .cancel) { editingModel = nil }
            Button("保存") {
                if let m = editingModel {
                    store.setModelAlias(m, alias: aliasText)
                }
                editingModel = nil
            }
        } message: {
            if let m = editingModel {
                Text("只改显示名称，实际调用仍使用 \(m)")
            }
        }
    }
}
