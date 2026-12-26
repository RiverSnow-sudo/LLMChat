import SwiftUI
import UIKit
struct ProviderSettingsView: View {
    @EnvironmentObject var store: ChatStore
    @Environment(\.dismiss) private var dismiss
    @State private var editTarget: EditTarget?
    @StateObject private var account = DeepSeekAccountManager.shared
    private var isDeepSeekSignedIn: Bool {
        store.providers.contains { $0.authStyle == .deepseekAccount && !$0.apiKey.isEmpty }
    }
    var body: some View {
        NavigationStack {
            List {
                Section("DeepSeek Harness 账号") {
                    if isDeepSeekSignedIn {
                        HStack {
                            Text("DeepSeek Harness")
                            Spacer()
                            Text("已登录").foregroundStyle(.green)
                        }
                        Button("退出登录", role: .destructive) {
                            store.signOutDeepSeekAccount()
                        }
                    } else if account.isSigningIn {
                        HStack {
                            Text("正在登录…")
                            Spacer()
                            if !account.status.isEmpty {
                                Text(account.status).font(.caption).foregroundStyle(.secondary)
                            }
                        }
                        Button("取消", role: .cancel) {
                            account.cancelSignIn()
                        }
                    } else {
                        Button("登录 DeepSeek Harness 账号") {
                            account.startSignIn()
                        }
                    }
                }
                Section("对话设置") {
                    NavigationLink {
                        SystemPromptView()
                    } label: {
                        HStack {
                            Text("System Prompt")
                            Spacer()
                            Text(store.systemPrompt.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? "未设置" : "已设置")
                                .foregroundStyle(.secondary)
                        }
                    }
                }
                Section("联网搜索") {
                    Picker("搜索服务", selection: $store.searchConfig.provider) {
                        Text("Tavily").tag(SearchProviderType.tavily)
                        Text("Serper").tag(SearchProviderType.serper)
                    }
                    SecureField("API Key", text: $store.searchConfig.apiKey)
                }
                Section("模型") {
                    NavigationLink {
                        ModelPickerView()
                    } label: {
                        HStack {
                            Text("当前模型")
                            Spacer()
                            Text(store.selectedModel.isEmpty ? "未选择" : store.selectedModel)
                                .foregroundStyle(.secondary)
                                .lineLimit(1)
                        }
                    }
                }
                Section("添加服务商") {
                    ForEach(ProviderPresets.all) { preset in
                        Button(preset.name) {
                            let p = ProviderConfig(name: preset.name,
                                                   baseURL: preset.baseURL,
                                                   authStyle: preset.authStyle,
                                                   models: preset.models)
                            store.providers.append(p)
                            store.persistAndSync()
                            editTarget = EditTarget(id: p.id)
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
            .onChange(of: store.searchConfig) { _, _ in
                store.persist()
                store.syncSettings()
            }
            .onChange(of: account.authorizeURL) { _, url in
                if let url { UIApplication.shared.open(url) }
            }
            .sheet(item: $editTarget) { target in
                NavigationStack {
                    ProviderEditSheet(providerID: target.id)
                }
            }
        }
    }
}
struct EditTarget: Identifiable {
    let id: UUID
}
struct ProviderEditSheet: View {
    @EnvironmentObject var store: ChatStore
    let providerID: UUID
    var body: some View {
        if let current = store.providers.first(where: { $0.id == providerID }) {
            ProviderEditView(provider: Binding(
                get: { store.providers.first(where: { $0.id == providerID }) ?? current },
                set: { newValue in
                    if let i = store.providers.firstIndex(where: { $0.id == providerID }) {
                        store.providers[i] = newValue
                    }
                }
            ))
        } else {
            Text("服务商已删除")
        }
    }
}
struct ProviderEditView: View {
    @Binding var provider: ProviderConfig
    @Environment(\.dismiss) private var dismiss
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
                    Text("DeepSeek Harness 账号").tag(AuthStyle.deepseekAccount)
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
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Button("完成") { dismiss() }
            }
        }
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
