import SwiftUI

struct SettingsHomeView: View {
    @EnvironmentObject var store: ChatStore
    @Environment(\.dismiss) private var dismiss
    @Environment(\.colorScheme) private var colorScheme
    @StateObject private var account = DeepSeekAccountManager.shared
    @AppStorage("themeMode") private var themeMode = "system"
    @AppStorage("showReasoning") private var showReasoning = false
    @AppStorage("developerMode") private var developerMode = false
    @State private var showProviders = false

    private var isSignedIn: Bool {
        store.providers.contains { $0.authStyle == .deepseekAccount && !$0.apiKey.isEmpty }
    }
    private var configuredCount: Int {
        store.providers.filter { !$0.apiKey.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }.count
    }
    private var accountValue: String {
        if isSignedIn {
            return account.profile?.name?.isEmpty == false ? account.profile!.name! : "已登录"
        }
        return account.isSigningIn ? "登录中…" : "未登录"
    }
    private var currentModelText: String {
        store.selectedModel.isEmpty ? "未选择" : store.displayName(for: store.selectedModel)
    }
    private var memoryCount: Int {
        store.modelMemories.values.filter { !$0.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }.count
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 10) {
                    sectionHeader("连接方式")
                    card {
                        if isSignedIn {
                            navRow(icon: "person.circle", title: "DeepSeek 账号", value: accountValue) {
                                DeepSeekAccountView()
                            }
                        } else {
                            buttonRow(icon: "person.circle", title: "DeepSeek 账号", value: accountValue) {
                                showProviders = true
                            }
                        }
                        rowDivider
                        buttonRow(icon: "key", title: "DeepSeek API Key", value: configuredCount > 0 ? "\(configuredCount) 个已配置" : "未设置") {
                            showProviders = true
                        }
                    }
                    footer("几种方式相互独立，配置任意一种就能开始对话。")

                    sectionHeader("默认模型")
                    card {
                        navRow(icon: "bubble.left", title: "会话", value: currentModelText) {
                            ModelPickerView()
                        }
                    }
                    footer("新建会话时使用的模型。在会话里换了模型，默认也会跟着变。")

                    card {
                        navRow(icon: "cpu", title: "模型", value: currentModelText) {
                            ModelPickerView()
                        }
                        rowDivider
                        navRow(icon: "brain", title: "模型记忆", value: memoryCount == 0 ? "未设置" : "\(memoryCount) 个模型") {
                            ModelMemoryView()
                        }
                        rowDivider
                        navRow(icon: "text.quote", title: "System Prompt", value: store.systemPrompt.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? "未设置" : "已设置") {
                            SystemPromptView()
                        }
                        rowDivider
                        toggleRow(icon: "globe", title: "联网搜索", isOn: $store.webSearch)
                        rowDivider
                        toggleRow(icon: "brain", title: "展示思考过程", isOn: $showReasoning)
                        rowDivider
                        HStack(spacing: 14) {
                            Image(systemName: "moon.fill")
                                .font(.system(size: 18, weight: .medium))
                                .frame(width: 26)
                            Text("深色模式")
                                .font(.system(size: 17, weight: .medium))
                            Spacer()
                            Picker("深色模式", selection: $themeMode) {
                                Text("跟随系统").tag("system")
                                Text("浅色").tag("light")
                                Text("深色").tag("dark")
                            }
                            .pickerStyle(.menu)
                            .labelsHidden()
                            .tint(.secondary)
                        }
                        .padding(.horizontal, 18)
                        .padding(.vertical, 12)
                        rowDivider
                        navRow(icon: "externaldrive", title: "备份与恢复", value: "") {
                            BackupView()
                        }
                        rowDivider
                        toggleRow(icon: "hammer.fill", title: "开发者模式", isOn: $developerMode)
                        if developerMode {
                            rowDivider
                            navRow(icon: "doc.text.magnifyingglass", title: "崩溃日志", value: "\(CrashLogger.shared.logFiles().count) 条") {
                                CrashLogsView()
                            }
                        }
                    }
                }
                .padding(.horizontal, 16)
                .padding(.top, 8)
                .padding(.bottom, 110)
            }
            .overlay(alignment: .bottom) {
                BottomTabBar(
                    selected: .menu,
                    onChats: { dismiss() },
                    onMenu: { UIImpactFeedbackGenerator(style: .light).impactOccurred() }
                )
            }
            .background(AppTheme.background(colorScheme).ignoresSafeArea())
            .navigationTitle("模型设置")
            .navigationBarTitleDisplayMode(.inline)
            .toolbarBackground(.hidden, for: .navigationBar)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Button {
                        dismiss()
                    } label: {
                        Image(systemName: "chevron.left")
                            .font(.system(size: 17, weight: .semibold))
                            .foregroundStyle(.primary)
                            .frame(width: 34, height: 34)
                            .contentShape(Rectangle())
                    }
                    .accessibilityLabel("返回")
                }
            }
            .sheet(isPresented: $showProviders) {
                ProviderSettingsView()
            }
            .onChange(of: store.webSearch) { _, _ in
                store.persist()
                store.syncSettings()
            }
            .onChange(of: developerMode) { _, isOn in
                if !isOn { CrashLogger.shared.deleteAll() }
            }
            .onAppear {
                let token = store.providers.first(where: { $0.authStyle == .deepseekAccount })?.apiKey ?? ""
                if !token.isEmpty { account.refresh(token: token) }
            }
        }
    }

    private func sectionHeader(_ text: String) -> some View {
        Text(text)
            .font(.system(size: 15, weight: .semibold))
            .foregroundStyle(.secondary)
            .padding(.horizontal, 8)
            .padding(.top, 8)
    }

    private func footer(_ text: String) -> some View {
        Text(text)
            .font(.system(size: 12))
            .foregroundStyle(.secondary)
            .padding(.horizontal, 8)
            .padding(.bottom, 4)
    }

    private func card<Content: View>(@ViewBuilder content: () -> Content) -> some View {
        VStack(spacing: 0) {
            content()
        }
        .background(AppTheme.card(colorScheme), in: RoundedRectangle(cornerRadius: 22, style: .continuous))
    }

    private var rowDivider: some View {
        Divider().padding(.leading, 58).opacity(0.5)
    }

    private func navRow<Destination: View>(icon: String, title: String, value: String, @ViewBuilder destination: @escaping () -> Destination) -> some View {
        NavigationLink {
            destination()
        } label: {
            HStack(spacing: 14) {
                Image(systemName: icon)
                    .font(.system(size: 18, weight: .medium))
                    .frame(width: 26)
                Text(title)
                    .font(.system(size: 17, weight: .medium))
                Spacer()
                if !value.isEmpty {
                    Text(value)
                        .font(.system(size: 15))
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                }
                Image(systemName: "chevron.right")
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(.tertiary)
            }
            .padding(.horizontal, 18)
            .padding(.vertical, 14)
            .contentShape(Rectangle())
            .foregroundStyle(.primary)
        }
        .buttonStyle(.plain)
    }

    private func buttonRow(icon: String, title: String, value: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack(spacing: 14) {
                Image(systemName: icon)
                    .font(.system(size: 18, weight: .medium))
                    .frame(width: 26)
                Text(title)
                    .font(.system(size: 17, weight: .medium))
                    .foregroundStyle(.primary)
                Spacer()
                if !value.isEmpty {
                    Text(value)
                        .font(.system(size: 15))
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                }
                Image(systemName: "chevron.right")
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(.tertiary)
            }
            .padding(.horizontal, 18)
            .padding(.vertical, 14)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }

    private func toggleRow(icon: String, title: String, isOn: Binding<Bool>) -> some View {
        HStack(spacing: 14) {
            Image(systemName: icon)
                .font(.system(size: 18, weight: .medium))
                .frame(width: 26)
            Text(title)
                .font(.system(size: 17, weight: .medium))
            Spacer()
            Toggle("", isOn: isOn)
                .labelsHidden()
                .tint(.green)
        }
        .padding(.horizontal, 18)
        .padding(.vertical, 10)
    }
}
