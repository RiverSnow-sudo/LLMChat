import SwiftUI

struct BottomTabBar: View {
    @Environment(\.colorScheme) private var colorScheme
    var selected: Tab = .chats
    let onChats: () -> Void
    let onMenu: () -> Void

    @State private var dragOffset: CGFloat = 0
    @State private var isDragging = false

    enum Tab {
        case chats
        case menu
    }

    var body: some View {
        Group {
            if #available(iOS 26.0, *) {
                GlassEffectContainer(spacing: 8) {
                    barContent
                        .modifier(BottomBarGlass())
                }
            } else {
                barContent
                    .modifier(BottomBarGlass())
            }
        }
        .padding(.horizontal, 36)
        .padding(.bottom, 6)
    }

    private var barContent: some View {
        GeometryReader { geo in
            let itemWidth = (geo.size.width - 10) / 2
            let baseX = selected == .menu ? itemWidth : 0
            let x = min(max(baseX + dragOffset, 0), itemWidth)
            ZStack(alignment: .topLeading) {
                Capsule()
                    .fill(Color.clear)
                    .frame(width: itemWidth, height: geo.size.height - 10)
                    .modifier(TabThumbGlass(colorScheme: colorScheme))
                    .offset(x: x + 5, y: 5)
                    .animation(isDragging ? nil : .spring(response: 0.36, dampingFraction: 0.78), value: selected)
                    .animation(isDragging ? nil : .spring(response: 0.36, dampingFraction: 0.78), value: dragOffset)
                HStack(spacing: 0) {
                    tabButton(icon: "bubble.left", isSelected: selected == .chats, action: onChats)
                    tabButton(icon: "square.grid.2x2", isSelected: selected == .menu, action: onMenu)
                }
                .padding(5)
            }
            .contentShape(Rectangle())
            .simultaneousGesture(
                DragGesture(minimumDistance: 0)
                    .onChanged { value in
                        if !isDragging { isDragging = true }
                        dragOffset = value.translation.width
                    }
                    .onEnded { value in
                        let finalX = baseX + value.translation.width
                        let target: Tab = finalX > itemWidth / 2 ? .menu : .chats
                        isDragging = false
                        dragOffset = 0
                        if target != selected {
                            if target == .menu { onMenu() } else { onChats() }
                        }
                    }
            )
        }
        .frame(height: 56)
    }

    private func tabButton(icon: String, isSelected: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: icon)
                .font(.system(size: 19, weight: .semibold))
                .foregroundStyle(isSelected ? Color.primary : Color.secondary)
                .frame(maxWidth: .infinity)
                .frame(height: 46)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }
}

private struct BottomBarGlass: ViewModifier {
    func body(content: Content) -> some View {
        if #available(iOS 26.0, *) {
            content
                .glassEffect(.regular.interactive(), in: Capsule())
        } else {
            content
                .background(.ultraThinMaterial, in: Capsule())
                .overlay(Capsule().stroke(Color.primary.opacity(0.08), lineWidth: 1))
                .shadow(color: Color.black.opacity(0.18), radius: 14, x: 0, y: 6)
        }
    }
}

private struct TabThumbGlass: ViewModifier {
    let colorScheme: ColorScheme
    func body(content: Content) -> some View {
        if #available(iOS 26.0, *) {
            content
                .glassEffect(.regular.tint(Color.white.opacity(colorScheme == .dark ? 0.16 : 0.5)).interactive(), in: Capsule())
        } else {
            content
                .background(
                    Capsule().fill(
                        LinearGradient(
                            colors: colorScheme == .dark
                                ? [Color.white.opacity(0.22), Color.white.opacity(0.08)]
                                : [Color.white.opacity(0.85), Color.white.opacity(0.5)],
                            startPoint: .top,
                            endPoint: .bottom
                        )
                    )
                )
                .overlay(Capsule().stroke(Color.white.opacity(0.18), lineWidth: 0.8))
        }
    }
}
