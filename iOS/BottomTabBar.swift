import SwiftUI

struct BottomTabBar: View {
    @Environment(\.colorScheme) private var colorScheme
    var selected: Tab = .chats
    let onChats: () -> Void
    let onMenu: () -> Void

    enum Tab {
        case chats
        case menu
    }

    var body: some View {
        HStack(spacing: 0) {
            tabButton(icon: "bubble.left", isSelected: selected == .chats, action: onChats)
            tabButton(icon: "square.grid.2x2", isSelected: selected == .menu, action: onMenu)
        }
        .padding(5)
        .background {
            GeometryReader { geo in
                let itemWidth = (geo.size.width - 10) / 2
                Capsule()
                    .fill(
                        LinearGradient(
                            colors: colorScheme == .dark
                                ? [Color.white.opacity(0.22), Color.white.opacity(0.08)]
                                : [Color.white.opacity(0.85), Color.white.opacity(0.5)],
                            startPoint: .top,
                            endPoint: .bottom
                        )
                    )
                    .overlay(Capsule().stroke(Color.white.opacity(0.18), lineWidth: 0.8))
                    .frame(width: itemWidth, height: geo.size.height - 10)
                    .offset(x: 5 + (selected == .menu ? itemWidth : 0), y: 5)
                    .animation(.spring(response: 0.36, dampingFraction: 0.78), value: selected)
            }
        }
        .modifier(BottomBarGlass())
        .padding(.horizontal, 36)
        .padding(.bottom, 6)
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
