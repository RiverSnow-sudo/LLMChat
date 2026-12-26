import SwiftUI

struct BottomTabBar: View {
    @Environment(\.colorScheme) private var colorScheme
    let onChats: () -> Void
    let onMenu: () -> Void

    var body: some View {
        HStack(spacing: 0) {
            tabButton(icon: "bubble.left", selected: true, action: onChats)
            tabButton(icon: "square.grid.2x2", selected: false, action: onMenu)
        }
        .padding(6)
        .background(AppTheme.card(colorScheme), in: Capsule())
        .overlay(
            Capsule().stroke(Color.primary.opacity(0.08), lineWidth: 1)
        )
        .shadow(color: Color.black.opacity(colorScheme == .dark ? 0.35 : 0.12), radius: 14, x: 0, y: 6)
        .padding(.horizontal, 36)
        .padding(.bottom, 6)
    }

    private func tabButton(icon: String, selected: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: icon)
                .font(.system(size: 20, weight: .semibold))
                .foregroundStyle(selected ? Color.primary : Color.secondary)
                .frame(maxWidth: .infinity)
                .frame(height: 48)
                .background(
                    Group {
                        if selected {
                            Capsule()
                                .fill(colorScheme == .dark ? Color.black.opacity(0.55) : Color(.systemBackground))
                        }
                    }
                )
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }
}
