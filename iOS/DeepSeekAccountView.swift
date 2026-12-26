import SwiftUI
import UIKit

struct DeepSeekAccountView: View {
    @EnvironmentObject var store: ChatStore
    @Environment(\.dismiss) private var dismiss
    @Environment(\.colorScheme) private var colorScheme
    @ObservedObject private var account = DeepSeekAccountManager.shared
    @State private var showSignOutConfirm = false

    private var token: String {
        store.providers.first(where: { $0.authStyle == .deepseekAccount })?.apiKey ?? ""
    }

    private func maskPhone(_ raw: String) -> String {
        let digits = raw.filter { $0.isNumber }
        if digits.count >= 7 {
            return "\(digits.prefix(3))******\(digits.suffix(2))"
        }
        return raw
    }

    var body: some View {
        ScrollView {
            VStack(spacing: 16) {
                HStack(spacing: 14) {
                    avatarView
                    VStack(alignment: .leading, spacing: 4) {
                        Text((account.profile?.name?.isEmpty == false ? account.profile?.name : nil) ?? "DeepSeek 账号")
                            .font(.headline)
                        if let phone = account.profile?.phone, !phone.isEmpty {
                            Text(maskPhone(phone))
                                .font(.caption)
                                .foregroundStyle(.secondary)
                        } else {
                            Text("已登录 · DeepSeek Harness")
                                .font(.caption)
                                .foregroundStyle(.secondary)
                        }
                    }
                    Spacer()
                    Button {
                        open("https://platform.deepseek.com")
                    } label: {
                        Image(systemName: "arrow.up.right")
                            .font(.system(size: 14, weight: .semibold))
                            .foregroundStyle(.secondary)
                            .frame(width: 32, height: 32)
                            .background(Color(.systemGray6), in: Circle())
                    }
                    .buttonStyle(.plain)
                }
                .padding(18)
                .background(AppTheme.card(colorScheme), in: RoundedRectangle(cornerRadius: 24, style: .continuous))

                VStack(alignment: .leading, spacing: 14) {
                    HStack(alignment: .firstTextBaseline) {
                        Text("充值余额")
                            .font(.subheadline)
                        Spacer()
                        if let balance = account.balance, !balance.isEmpty {
                            Text(balance)
                                .font(.title3.weight(.semibold))
                        } else {
                            Text("在 DeepSeek 平台查看")
                                .font(.footnote)
                                .foregroundStyle(.secondary)
                        }
                    }
                    Divider()
                    HStack {
                        Button {
                            open("https://platform.deepseek.com/usage")
                        } label: {
                            Text("查询用量")
                                .font(.subheadline.weight(.medium))
                                .foregroundStyle(.primary)
                                .padding(.horizontal, 18)
                                .padding(.vertical, 11)
                                .overlay(Capsule().stroke(Color(.separator), lineWidth: 1))
                        }
                        .buttonStyle(.plain)
                        Spacer()
                        Button {
                            open("https://platform.deepseek.com/top_up")
                        } label: {
                            Text("充值")
                                .font(.subheadline.weight(.semibold))
                                .foregroundStyle(colorScheme == .dark ? Color.black : Color.white)
                                .padding(.horizontal, 22)
                                .padding(.vertical, 11)
                                .background(colorScheme == .dark ? Color.white : Color.black, in: Capsule())
                        }
                        .buttonStyle(.plain)
                    }
                }
                .padding(18)
                .background(AppTheme.card(colorScheme), in: RoundedRectangle(cornerRadius: 24, style: .continuous))

                Button {
                    showSignOutConfirm = true
                } label: {
                    Text("退出登录")
                        .font(.body.weight(.medium))
                        .foregroundStyle(.red)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 16)
                        .background(AppTheme.card(colorScheme), in: RoundedRectangle(cornerRadius: 24, style: .continuous))
                }
                .buttonStyle(.plain)

                Spacer(minLength: 0)
            }
            .padding(16)
        }
        .background(AppTheme.background(colorScheme).ignoresSafeArea())
        .navigationTitle("账号与余额")
        .navigationBarTitleDisplayMode(.inline)
        .confirmationDialog("退出 DeepSeek Harness 账号？", isPresented: $showSignOutConfirm, titleVisibility: .visible) {
            Button("退出登录", role: .destructive) {
                store.signOutDeepSeekAccount()
                dismiss()
            }
            Button("取消", role: .cancel) {}
        }
        .onAppear {
            account.refresh(token: token)
        }
    }

    @ViewBuilder
    private var avatarView: some View {
        if let s = account.profile?.avatarURL, let url = URL(string: s) {
            AsyncImage(url: url) { phase in
                if let image = phase.image {
                    image.resizable().scaledToFill()
                } else {
                    ConversationAvatarView(base64: nil, size: 56)
                }
            }
            .frame(width: 56, height: 56)
            .clipShape(Circle())
        } else {
            ConversationAvatarView(base64: nil, size: 56)
        }
    }

    private func open(_ string: String) {
        if let url = URL(string: string) {
            UIApplication.shared.open(url)
        }
    }
}
