import SwiftUI
import UIKit
struct ProviderSettingsView: View {
    @EnvironmentObject var store: ChatStore
    @Environment(\.dismiss) private var dismiss
    @State private var draft: ProviderConfig?
    @State private var showPresetPicker = false
    @State private var showSignOutConfirm = false
    @AppStorage("themeMode") private var themeMode = "system"
    @AppStorage("developerMode") private var developerMode = false
    @Environment(\.colorScheme) private var colorScheme
    @StateObject private var account = DeepSeekAccountManager.shared
    private var isDeepSeekSignedIn: Bool {
        store.providers.contains { $0.authStyle == .deepseekAccount && !$0.apiKey.isEmpty }
    }
    private func presetProvider(_ preset: ProviderPreset) -> ProviderConfig {
        ProviderConfig(name: preset.name,
                       baseURL: preset.baseURL,
                       authStyle: preset.authStyle,
                       models: preset.models)
    }
    private func subtitle(for p: ProviderConfig) -> String {
        if p.authStyle == .deepseekAccount { return "DeepSeek Harness 账号" }
        if let host = URL(string: p.baseURL)?.host, !host.isEmpty { return host }
        return p.baseURL.isEmpty ? "未填写 Base URL" : p.baseURL
    }
    var body: some View {
        NavigationStack {
            List {
                Section {
                    if isDeepSeekSignedIn {
                        Button {
                            showSignOutConfirm = true
                        } label: {
                            HStack {
                                Text("DeepSeek Harness 账号")
                                    .foregroundStyle(.primary)
                                Spacer()
                                Text("已登录").foregroundStyle(.green)
                                Image(systemName: "chevron.right")
                                    .font(.caption.weight(.semibold))
                                    .foregroundStyle(.tertiary)
                            }
                        }
                    } else if account.isSigningIn {
                        HStack {
                            Text("DeepSeek Harness 账号")
                            Spacer()
                            Text(account.status.isEmpty ? "正在登录…" : account.status)
                                .font(.caption)
                                .foregroundStyle(.secondary)
                        }
                        Button("取消登录", role: .cancel) {
                            account.cancelSignIn()
                        }
                    } else {
                        Button {
                            account.startSignIn()
                        } label: {
                            HStack {
                                Text("DeepSeek Harness 账号")
                                    .foregroundStyle(.primary)
                                Spacer()
                                Text("未登录").foregroundStyle(.secondary)
                                Image(systemName: "chevron.right")
                                    .font(.caption.weight(.semibold))
                                    .foregroundStyle(.tertiary)
                            }
                        }
                    }

                    ForEach($store.providers) { $p in
                        NavigationLink {
                            ProviderEditView(provider: $p)
                        } label: {
                            VStack(alignment: .leading, spacing: 2) {
                                HStack(spacing: 6) {
                                    Text(p.name)
                                        .foregroundStyle(.primary)
                                    Spacer()
                                    if p.apiKey.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                                        Text("缺少密钥").foregroundStyle(.red)
                                    } else {
                                        Text("已配置").foregroundStyle(.green)
                                    }
                                }
                                Text(subtitle(for: p))
                                    .font(.caption)
                                    .foregroundStyle(.secondary)
                                    .lineLimit(1)
                            }
                        }
                    }
                    .onDelete { idx in
                        store.providers.remove(atOffsets: idx)
                        store.persistAndSync()
                    }
                } footer: {
                    Text("填入提供商的 API 密钥即可使用其模型。")
                }

                Section {
                    Button {
                        showPresetPicker = true
                    } label: {
                        Label("添加模型提供商", systemImage: "plus")
                            .font(.body.weight(.medium))
                            .foregroundStyle(.primary)
                    }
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
                    NavigationLink {
                        ModelMemoryView()
                    } label: {
                        HStack {
                            Text("模型记忆")
                            Spacer()
                            let count = store.modelMemories.values.filter { !$0.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }.count
                            Text(count == 0 ? "未设置" : "\(count) 个模型")
                                .foregroundStyle(.secondary)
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
                    Text("使用 DeepSeek 原生搜索，需要 DeepSeek 服务商或 DeepSeek Harness 账号。")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
                Section("外观") {
                    Picker("深色模式", selection: $themeMode) {
                        Text("跟随系统").tag("system")
                        Text("浅色").tag("light")
                        Text("深色").tag("dark")
                    }
                }
                Section {
                    Toggle("开发者模式", isOn: $developerMode)
                    if developerMode {
                        NavigationLink {
                            CrashLogsView()
                        } label: {
                            HStack {
                                Text("崩溃日志")
                                Spacer()
                                Text("\(CrashLogger.shared.logFiles().count) 条")
                                    .foregroundStyle(.secondary)
                            }
                        }
                    }
                } header: {
                    Text("开发者")
                } footer: {
                    Text("崩溃时自动保存日志，保留 7 天后自动删除。开发者模式只影响是否显示日志入口。")
                }
            }
            .appScreenBackground(colorScheme)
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
            .confirmationDialog("退出 DeepSeek Harness 账号？", isPresented: $showSignOutConfirm, titleVisibility: .visible) {
                Button("退出登录", role: .destructive) {
                    store.signOutDeepSeekAccount()
                }
                Button("取消", role: .cancel) {}
            }
            .sheet(isPresented: $showPresetPicker) {
                NavigationStack {
                    List {
                        Section {
                            ForEach(ProviderPresets.all) { preset in
                                Button {
                                    showPresetPicker = false
                                    let p = presetProvider(preset)
                                    DispatchQueue.main.asyncAfter(deadline: .now() + 0.35) {
                                        draft = p
                                    }
                                } label: {
                                    VStack(alignment: .leading, spacing: 2) {
                                        Text(preset.name)
                                            .foregroundStyle(.primary)
                                        Text(preset.baseURL.isEmpty ? "手动填写 Base URL" : preset.baseURL)
                                            .font(.caption)
                                            .foregroundStyle(.secondary)
                                            .lineLimit(1)
                                    }
                                }
                            }
                        } footer: {
                            Text("选择服务商后填写 API Key，填好才会加入列表。")
                        }
                    }
                    .appScreenBackground(colorScheme)
                    .navigationTitle("添加模型提供商")
                    .navigationBarTitleDisplayMode(.inline)
                    .toolbar {
                        ToolbarItem(placement: .cancellationAction) {
                            Button("取消") { showPresetPicker = false }
                        }
                    }
                }
                .presentationDetents([.medium, .large])
            }
            .sheet(item: $draft) { provider in
                NavigationStack {
                    ProviderDraftEditView(provider: provider)
                }
            }
        }
    }
}
struct ProviderDraftEditView: View {
    @EnvironmentObject var store: ChatStore
    @Environment(\.dismiss) private var dismiss
    @State private var provider: ProviderConfig
    @State private var showMissingKey = false
    init(provider: ProviderConfig) {
        _provider = State(initialValue: provider)
    }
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
        .captureColorSchemeBackground()
        .navigationTitle(provider.name)
        .toolbar {
            ToolbarItem(placement: .cancellationAction) {
                Button("取消") { dismiss() }
            }
            ToolbarItem(placement: .topBarTrailing) {
                Button("完成") {
                    let key = provider.apiKey.trimmingCharacters(in: .whitespacesAndNewlines)
                    guard !key.isEmpty else {
                        showMissingKey = true
                        return
                    }
                    provider.apiKey = key
                    store.providers.append(provider)
                    store.persistAndSync()
                    dismiss()
                }
            }
        }
        .alert("请先填写 API Key", isPresented: $showMissingKey) {
            Button("确定", role: .cancel) {}
        }
    }
    private func refreshModels() async {
        do {
            let models = try await LLMClient(provider: provider).fetchModels()
            provider.models = models
        } catch {
            // 拉取失败不阻断，用户可手动填写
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
        .captureColorSchemeBackground()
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
