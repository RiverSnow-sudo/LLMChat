import SwiftUI

enum MenuDestination: String, Identifiable {
    case providers
    case model
    case memory
    case systemPrompt
    case backup
    case crashLogs
    var id: String { rawValue }
}

struct SideMenuView: View {
    @EnvironmentObject var store: ChatStore
    @Environment(\.colorScheme) private var colorScheme
    @AppStorage("themeMode") private var themeMode = "system"
    @AppStorage("developerMode") private var developerMode = false
    @AppStorage("showReasoning") private var showReasoning = false

    let onClose: () -> Void
    let onOpen: (MenuDestination) -> Void
    let onNewConversation: () -> Void

    private var configuredCount: Int {
        store.providers.filter { !$0.apiKey.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }.count
    }
    private var memoryCount: Int {
        store.modelMemories.values.filter { !$0.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }.count
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack {
                Text("LLMChat")
                    .font(.system(size: 30, weight: .bold))
                Spacer()
            }
            .padding(.horizontal, 22)
            .padding(.top, 64)
            .padding(.bottom, 18)

            ScrollView(showsIndicators: false) {
                VStack(alignment: .leading, spacing: 2) {
                    menuRow(icon: "cpu", title: "模型提供商", subtitle: "\(configuredCount) 个已配置") {
                        onOpen(.providers)
                    }
                    menuRow(icon: "sparkles", title: "当前模型", subtitle: store.selectedModel.isEmpty ? "未选择" : store.displayName(for: store.selectedModel)) {
                        onOpen(.model)
                    }
                    menuRow(icon: "brain", title: "模型记忆", subtitle: memoryCount == 0 ? "未设置" : "\(memoryCount) 个模型有记忆") {
                        onOpen(.memory)
                    }
                    menuRow(icon: "text.quote", title: "System Prompt", subtitle: store.systemPrompt.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? "未设置" : "已设置") {
                        onOpen(.systemPrompt)
                    }

                    Divider().padding(.horizontal, 22).padding(.vertical, 8).opacity(0.5)

                    HStack(spacing: 14) {
                        Image(systemName: "moon.fill")
                            .font(.system(size: 17, weight: .medium))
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
                    .padding(.horizontal, 22)
                    .padding(.vertical, 12)

                    toggleRow(icon: "brain", title: "展示思考过程", isOn: $showReasoning)

                    Divider().padding(.horizontal, 22).padding(.vertical, 8).opacity(0.5)

                    menuRow(icon: "externaldrive", title: "备份与恢复", subtitle: "导出或导入全部对话") {
                        onOpen(.backup)
                    }

                    Divider().padding(.horizontal, 22).padding(.vertical, 8).opacity(0.5)

                    toggleRow(icon: "hammer.fill", title: "开发者模式", isOn: $developerMode)
                    if developerMode {
                        menuRow(icon: "doc.text.magnifyingglass", title: "崩溃日志", subtitle: "\(CrashLogger.shared.logFiles().count) 条") {
                            onOpen(.crashLogs)
                        }
                    }
                }
                .padding(.bottom, 20)
            }

            Text("版本 \(Bundle.main.object(forInfoDictionaryKey: "LLMChatBetaVersion") as? String ?? Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "")")
                .font(.system(size: 12))
                .foregroundStyle(.secondary)
                .padding(.horizontal, 22)
                .padding(.bottom, 10)
            HStack {
                Button {
                    onNewConversation()
                } label: {
                    HStack(spacing: 8) {
                        Image(systemName: "square.and.pencil")
                            .font(.system(size: 16, weight: .semibold))
                        Text("新会话")
                            .font(.system(size: 16, weight: .semibold))
                    }
                    .foregroundStyle(colorScheme == .dark ? Color.black : Color.white)
                    .padding(.horizontal, 22)
                    .padding(.vertical, 14)
                    .background(colorScheme == .dark ? Color.white : Color.black, in: Capsule())
                }
                .buttonStyle(.plain)
                Spacer()
            }
            .padding(.horizontal, 22)
            .padding(.bottom, 28)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
        .background(AppTheme.background(colorScheme).ignoresSafeArea())
        .overlay(alignment: .trailing) {
            Rectangle()
                .fill(Color(.separator).opacity(0.4))
                .frame(width: 0.5)
                .ignoresSafeArea()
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

    private func menuRow(icon: String, title: String, subtitle: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack(spacing: 14) {
                Image(systemName: icon)
                    .font(.system(size: 17, weight: .medium))
                    .frame(width: 26)
                VStack(alignment: .leading, spacing: 2) {
                    Text(title)
                        .font(.system(size: 17, weight: .medium))
                        .foregroundStyle(.primary)
                    Text(subtitle)
                        .font(.system(size: 12))
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                }
                Spacer()
                Image(systemName: "chevron.right")
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(.tertiary)
            }
            .padding(.horizontal, 22)
            .padding(.vertical, 12)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }

    private func toggleRow(icon: String, title: String, isOn: Binding<Bool>) -> some View {
        HStack(spacing: 14) {
            Image(systemName: icon)
                .font(.system(size: 17, weight: .medium))
                .frame(width: 26)
            Text(title)
                .font(.system(size: 17, weight: .medium))
            Spacer()
            Toggle("", isOn: isOn)
                .labelsHidden()
                .tint(.green)
        }
        .padding(.horizontal, 22)
        .padding(.vertical, 8)
    }
}
