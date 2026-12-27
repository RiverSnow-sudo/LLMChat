import SwiftUI
import UIKit
struct ConversationListView: View {
    @EnvironmentObject var store: ChatStore
    @Environment(\.colorScheme) private var colorScheme
    @State private var showMenu = false
    @State private var menuDestination: MenuDestination?
    @State private var path: [UUID] = []
    @State private var renameTarget: Conversation?
    @State private var renameText = ""
    @State private var quickViewTarget: Conversation?
    @State private var searchText = ""
    @State private var showSettingsPage = false
    @State private var settingsTabBarVisible = true

    private var items: [Conversation] { store.displayConversations }
    private var menuWidth: CGFloat { min(UIScreen.main.bounds.width * 0.82, 340) }
    private var filteredItems: [Conversation] {
        let q = searchText.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !q.isEmpty else { return items }
        return items.filter { c in
            c.title.localizedCaseInsensitiveContains(q) ||
            c.messages.contains { $0.content.localizedCaseInsensitiveContains(q) }
        }
    }

    var body: some View {
        ZStack {
            if showSettingsPage {
                SettingsHomeView(onBack: {
                    withAnimation(.easeInOut(duration: 0.22)) { showSettingsPage = false }
                }, tabBarVisible: $settingsTabBarVisible)
                .transition(.opacity)
            } else {
                listView
                    .transition(.opacity)
            }
        }
        .overlay(alignment: .bottom) {
            if !showMenu && (showSettingsPage ? settingsTabBarVisible : path.isEmpty) {
                BottomTabBar(
                    selected: showSettingsPage ? .menu : .chats,
                    onChats: {
                        if showSettingsPage {
                            UIImpactFeedbackGenerator(style: .medium).impactOccurred()
                            settingsTabBarVisible = true
                            withAnimation(.easeInOut(duration: 0.22)) { showSettingsPage = false }
                        } else {
                            withAnimation(.spring(response: 0.36, dampingFraction: 0.82)) { showMenu = false }
                            if !path.isEmpty { path = [] }
                        }
                    },
                    onMenu: {
                        UIImpactFeedbackGenerator(style: .medium).impactOccurred()
                        if !showSettingsPage {
                            settingsTabBarVisible = true
                            withAnimation(.easeInOut(duration: 0.22)) { showSettingsPage = true }
                        }
                    }
                )
                .ignoresSafeArea(.keyboard, edges: .bottom)
            }
        }
        .animation(.easeInOut(duration: 0.22), value: showSettingsPage)
    }

    private var listView: some View {
        NavigationStack(path: $path) {
            List {
                ForEach(filteredItems) { conv in
                    NavigationLink(value: conv.id) {
                        VStack(alignment: .leading, spacing: 4) {
                            HStack(spacing: 6) {
                                if conv.isPinned {
                                    Image(systemName: "pin.fill").font(.caption2).foregroundStyle(.secondary)
                                }
                                Text(conv.title).font(.headline)
                            }
                            Text(conv.messages.last?.content ?? "空对话")
                                .font(.caption)
                                .foregroundStyle(.secondary)
                                .lineLimit(1)
                        }
                    }
                    .contextMenu {
                        Button {
                            renameText = conv.title
                            renameTarget = conv
                        } label: {
                            Label("重命名", systemImage: "pencil")
                        }
                        Button {
                            store.togglePinned(conv.id)
                        } label: {
                            Label(conv.isPinned ? "取消置顶" : "置顶", systemImage: conv.isPinned ? "pin.slash" : "pin")
                        }
                        Button {
                            quickViewTarget = conv
                        } label: {
                            Label("快速查看", systemImage: "eye")
                        }
                    } preview: {
                        ConversationPreviewCard(conversation: conv)
                    }
                }
                .onDelete { idx in
                    for i in idx { store.deleteConversation(filteredItems[i].id) }
                }
            }
            .scrollDismissesKeyboard(.immediately)
            .contentMargins(.bottom, 76, for: .scrollContent)
            .appScreenBackground(colorScheme)
            .navigationTitle("对话")
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Button {
                        openWithHaptic()
                    } label: {
                        VStack(alignment: .leading, spacing: 4) {
                            Capsule().fill(Color.primary).frame(width: 15, height: 2.4)
                            Capsule().fill(Color.primary).frame(width: 10, height: 2.4)
                        }
                        .frame(width: 17, alignment: .leading)
                        .frame(width: 24, height: 24)
                        .contentShape(Rectangle())
                    }
                    .accessibilityLabel("设置")
                }
                ToolbarItem(placement: .topBarTrailing) {
                    Button {
                        let c = store.newConversation()
                        path = [c.id]
                    } label: {
                        Image(systemName: "square.and.pencil")
                    }
                }
            }
            .searchable(text: $searchText, placement: .navigationBarDrawer(displayMode: .always), prompt: "搜索对话")
            .navigationDestination(for: UUID.self) { id in
                ChatView(conversationID: id, path: $path)
            }
            .sheet(item: $quickViewTarget) { conv in
                ConversationQuickView(conversation: conv)
            }
            .alert("重命名对话", isPresented: Binding(
                get: { renameTarget != nil },
                set: { if !$0 { renameTarget = nil } }
            )) {
                TextField("标题", text: $renameText)
                Button("取消", role: .cancel) { renameTarget = nil }
                Button("确定") {
                    if let t = renameTarget { store.renameConversation(t.id, title: renameText) }
                    renameTarget = nil
                }
            }
        }
        .overlay {
            ZStack(alignment: .leading) {
                if showMenu {
                    Color.black.opacity(0.45)
                        .ignoresSafeArea()
                        .onTapGesture { closeMenu() }
                        .transition(.opacity)
                }
                SideMenuView(
                    onClose: closeMenu,
                    onOpen: openDestination,
                    onNewConversation: newConversationFromMenu
                )
                .frame(width: menuWidth)
                .frame(maxHeight: .infinity)
                .background(AppTheme.background(colorScheme).ignoresSafeArea())
                .ignoresSafeArea(edges: .vertical)
                .offset(x: showMenu ? 0 : -(menuWidth + 40))
                .opacity(showMenu ? 1 : 0)
                .allowsHitTesting(showMenu)
                .accessibilityHidden(!showMenu)
            }
            .zIndex(30)
            .simultaneousGesture(
                DragGesture(minimumDistance: 30)
                    .onEnded { value in
                        if showMenu, value.translation.width < -70, abs(value.translation.height) < 70 {
                            closeMenu()
                        }
                    }
            )
        }
        .simultaneousGesture(
            DragGesture(minimumDistance: 30)
                .onEnded { value in
                    if path.isEmpty, !showMenu, value.translation.width > 70, abs(value.translation.height) < 70 {
                        openWithHaptic()
                    }
                }
        )
        .animation(.spring(response: 0.36, dampingFraction: 0.82), value: showMenu)
        .sheet(item: $menuDestination) { dest in
            switch dest {
            case .providers:
                ProviderSettingsView()
            case .model:
                NavigationStack {
                    ModelPickerView()
                        .toolbar {
                            ToolbarItem(placement: .cancellationAction) {
                                Button("关闭") { menuDestination = nil }
                            }
                        }
                }
            case .memory:
                NavigationStack {
                    ModelMemoryView()
                        .toolbar {
                            ToolbarItem(placement: .cancellationAction) {
                                Button("关闭") { menuDestination = nil }
                            }
                        }
                }
            case .systemPrompt:
                NavigationStack {
                    SystemPromptView()
                        .toolbar {
                            ToolbarItem(placement: .cancellationAction) {
                                Button("关闭") { menuDestination = nil }
                            }
                        }
                }
            case .backup:
                NavigationStack {
                    BackupView()
                        .toolbar {
                            ToolbarItem(placement: .cancellationAction) {
                                Button("关闭") { menuDestination = nil }
                            }
                        }
                }
            case .crashLogs:
                NavigationStack {
                    CrashLogsView()
                        .toolbar {
                            ToolbarItem(placement: .cancellationAction) {
                                Button("关闭") { menuDestination = nil }
                            }
                        }
                }
            }
        }
    }

    private func openWithHaptic() {
        UIImpactFeedbackGenerator(style: .medium).impactOccurred()
        withAnimation(.spring(response: 0.36, dampingFraction: 0.82)) { showMenu = true }
    }

    private func closeMenu() {
        withAnimation(.spring(response: 0.36, dampingFraction: 0.82)) { showMenu = false }
    }

    private func openDestination(_ dest: MenuDestination) {
        closeMenu()
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.3) {
            menuDestination = dest
        }
    }

    private func newConversationFromMenu() {
        closeMenu()
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.3) {
            let c = store.newConversation()
            path = [c.id]
        }
    }
}
struct ConversationPreviewCard: View {
    let conversation: Conversation
    private var recentMessages: [ChatMessage] {
        Array(conversation.messages.suffix(6))
    }
    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(conversation.title).font(.headline).lineLimit(1)
            if recentMessages.isEmpty {
                Text("空对话").font(.caption).foregroundStyle(.secondary)
            } else {
                ForEach(recentMessages) { m in
                    HStack(alignment: .top, spacing: 8) {
                        Text(m.role == "user" ? "你" : "AI")
                            .font(.caption2)
                            .foregroundStyle(.secondary)
                        Text(m.content)
                            .font(.subheadline)
                            .lineLimit(4)
                            .multilineTextAlignment(.leading)
                    }
                }
            }
        }
        .padding(20)
        .frame(width: 360, height: 430, alignment: .topLeading)
        .background(Color(.systemBackground))
        .clipShape(RoundedRectangle(cornerRadius: 32, style: .continuous))
    }
}
