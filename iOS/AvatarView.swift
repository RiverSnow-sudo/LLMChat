import SwiftUI
import UIKit

/// 默认头像用的 App 图标，优先取资源目录里的 AppAvatar，取不到再读主图标文件。
enum AppIconLoader {
    static let image: UIImage? = {
        if let img = UIImage(named: "AppAvatar") { return img }
        if let icons = Bundle.main.infoDictionary?["CFBundleIcons"] as? [String: Any],
           let primary = icons["CFBundlePrimaryIcon"] as? [String: Any],
           let files = primary["CFBundleIconFiles"] as? [String] {
            for name in files.reversed() {
                if let img = UIImage(named: name) { return img }
            }
        }
        return nil
    }()
}

/// 对话头像：默认显示 App 图标，传了自定义头像（base64）就显示自定义的。
struct ConversationAvatarView: View {
    let base64: String?
    var size: CGFloat = 28

    var body: some View {
        ZStack {
            if let b = base64, let data = Data(base64Encoded: b), let ui = UIImage(data: data) {
                Image(uiImage: ui)
                    .resizable()
                    .scaledToFill()
            } else if let app = AppIconLoader.image {
                Image(uiImage: app)
                    .resizable()
                    .scaledToFill()
            } else {
                Color.accentColor
                Image(systemName: "bubble.left.and.bubble.right.fill")
                    .font(.system(size: size * 0.45, weight: .semibold))
                    .foregroundStyle(.white)
            }
        }
        .frame(width: size, height: size)
        .clipShape(RoundedRectangle(cornerRadius: size * 0.24, style: .continuous))
    }
}
