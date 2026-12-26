import SwiftUI

enum AppTheme {
    /// 深色模式背景：90% 的黑（#1A1A1A）。
    static let darkBackground = Color(red: 0.1, green: 0.1, blue: 0.1)
    /// 深色模式下的卡片/次级背景。
    static let darkCard = Color(red: 0.16, green: 0.16, blue: 0.18)

    static func background(_ scheme: ColorScheme) -> Color {
        scheme == .dark ? darkBackground : Color(.systemBackground)
    }

    static func card(_ scheme: ColorScheme) -> Color {
        scheme == .dark ? darkCard : Color(.secondarySystemBackground)
    }
}

extension View {
    /// 统一页面背景：深色模式用 90% 的黑，浅色模式保持系统背景。
    func appScreenBackground(_ scheme: ColorScheme) -> some View {
        self
            .scrollContentBackground(.hidden)
            .background(AppTheme.background(scheme).ignoresSafeArea())
    }
}

private struct ScreenBackgroundModifier: ViewModifier {
    @Environment(\.colorScheme) private var colorScheme
    func body(content: Content) -> some View {
        content
            .scrollContentBackground(.hidden)
            .background(AppTheme.background(colorScheme).ignoresSafeArea())
    }
}

extension View {
    /// 自动读取当前配色方案，套用深色模式 90% 黑的背景。
    func captureColorSchemeBackground() -> some View {
        modifier(ScreenBackgroundModifier())
    }
}
