import SwiftUI
struct ProviderSettingsView: View {
    @EnvironmentObject var store: ChatStore
    @Environment(\.dismiss) private var dismiss
    var body: some View {
        NavigationStack {
            List {
                Section("添加服务商") {
                    ForEach(ProviderPresets.all) { preset in
                        Button(preset.name) {
                            store.providers.append(
                                ProviderConfig(name: preset.name,
                                               baseURL: preset.baseURL,
                                               authStyle: preset.authStyle,
                                               models: preset.models)
                            )
                            store.persistAndSync()
                        }
                    }
                }
                Section("已添加") {
                    ForEach($store.providers) { $p in
                        NavigationLink(p.name) {
                            ProviderEditView(provider: $p)
                        }
                    }
                    .onDelete { idx in
                        store.providers.remove(atOffsets: idx)
                        store.persistAndSync()
                    }
                }
            }
            .navigationTitle("API 设置")
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button("完成") { dismiss() }
                }
            }
            .onChange(of: store.providers) { _, _ in
                store.persistAndSync()
            }
        }
    }
}
struct ProviderEditView: View {
    @Binding var provider: ProviderConfig
    @State private var status = ""
    var body: some View {
        Form {
            Section("基本信息") {
                TextField("名称", text: $provider.name)
                TextField("Base URL", text: $provider.baseURL)
                    .textInputAutocapitalization(.never)
                    .autocorrectionDisabled()
                SecureField("API Key", text: $provider.apiKey)
                Picker("鉴权方式", selection: $provider.authStyle) {
                    Text("Authorization: Bearer").tag(AuthStyle.bearer)
                    Text("x-api-key").tag(AuthStyle.xApiKey)
                }
            }
            Section("模型") {
                Button("从服务端拉取模型列表") {
                    Task { await refreshModels() }
                }
                if !status.isEmpty {
                    Text(status).font(.caption).foregroundStyle(.secondary)
                }
                TextField("手动输入模型名，用逗号分隔",
                          text: Binding(
                            get: { provider.models.joined(separator: ", ") },
                            set: { newValue in
                                provider.models = newValue
                                    .split(separator: ",")
                                    .map { $0.trimmingCharacters(in: .whitespaces) }
                                    .filter { !$0.isEmpty }
                            }
                          ))
            }
        }
        .navigationTitle(provider.name)
    }
    private func refreshModels() async {
        status = "拉取中…"
        do {
            let models = try await LLMClient(provider: provider).fetchModels()
            provider.models = models
            status = "已拉取 \(models.count) 个模型"
        } catch {
            status = "失败：\(error.localizedDescription)"
        }
    }
}
