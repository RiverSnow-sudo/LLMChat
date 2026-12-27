import SwiftUI
import UIKit
import Photos

@MainActor
final class RecentPhotosLoader: ObservableObject {
    @Published var images: [UIImage] = []

    func load() {
        let status = PHPhotoLibrary.authorizationStatus(for: .readWrite)
        if status == .authorized || status == .limited {
            fetchRecent()
        } else if status == .notDetermined {
            PHPhotoLibrary.requestAuthorization(for: .readWrite) { newStatus in
                guard newStatus == .authorized || newStatus == .limited else { return }
                Task { @MainActor in
                    self.fetchRecent()
                }
            }
        }
    }

    private func fetchRecent() {
        Task.detached(priority: .userInitiated) { [weak self] in
            let opts = PHFetchOptions()
            opts.sortDescriptors = [NSSortDescriptor(key: "creationDate", ascending: false)]
            opts.fetchLimit = 8
            let assets = PHAsset.fetchAssets(with: .image, options: opts)
            let manager = PHImageManager.default()
            let requestOptions = PHImageRequestOptions()
            requestOptions.isSynchronous = true
            requestOptions.deliveryMode = .highQualityFormat
            requestOptions.resizeMode = .fast
            let size = CGSize(width: 300, height: 300)
            var collected: [UIImage] = []
            assets.enumerateObjects { asset, _, _ in
                manager.requestImage(for: asset, targetSize: size, contentMode: .aspectFill, options: requestOptions) { img, _ in
                    if let img { collected.append(img) }
                }
            }
            let result = collected
            await MainActor.run {
                self?.images = result
            }
        }
    }
}

struct AttachmentPanel: View {
    let onPhoto: () -> Void
    let onPickRecent: (UIImage) -> Void
    let onCamera: () -> Void
    let onFile: () -> Void
    let onConnector: () -> Void
    let onMention: () -> Void
    let onSideQuestion: () -> Void
    let onScheduled: () -> Void
    let onDismiss: () -> Void

    @Environment(\.colorScheme) private var colorScheme
    @StateObject private var loader = RecentPhotosLoader()

    var body: some View {
        VStack(spacing: 16) {
            Capsule()
                .fill(Color.gray.opacity(0.4))
                .frame(width: 40, height: 5)
                .padding(.top, 10)

            if !loader.images.isEmpty {
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 8) {
                        ForEach(Array(loader.images.enumerated()), id: \.offset) { _, img in
                            Button {
                                onPickRecent(img)
                            } label: {
                                Image(uiImage: img)
                                    .resizable()
                                    .scaledToFill()
                                    .frame(width: 92, height: 92)
                                    .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
                            }
                            .buttonStyle(.plain)
                            .accessibilityLabel("选择照片")
                        }
                    }
                    .padding(.horizontal, 16)
                }
                .frame(height: 92)
            }

            HStack(spacing: 12) {
                item(title: "照片", systemImage: "photo.on.rectangle", action: onPhoto)
                item(title: "相机", systemImage: "camera", action: onCamera)
                item(title: "文件", systemImage: "folder", action: onFile)
                item(title: "连接器", systemImage: "link", action: onConnector)
            }
            .padding(.horizontal, 16)

            VStack(spacing: 0) {
                row(icon: "at", title: "提到文件或对话", action: onMention, chevron: true)
                Divider().padding(.leading, 52)
                row(icon: "bubble.left.and.bubble.right", title: "旁支提问", action: onSideQuestion)
                Divider().padding(.leading, 52)
                row(icon: "clock", title: "定时任务", action: onScheduled)
            }
            .background(AppTheme.card(colorScheme), in: RoundedRectangle(cornerRadius: 22, style: .continuous))
            .padding(.horizontal, 16)

        }
        .frame(maxWidth: .infinity)
        .padding(.bottom, 34)
        .background(AppTheme.background(colorScheme))
        .clipShape(UnevenRoundedRectangle(topLeadingRadius: 34, bottomLeadingRadius: 0, bottomTrailingRadius: 0, topTrailingRadius: 34, style: .continuous))
        .overlay(alignment: .top) {
            Capsule()
                .fill(Color.clear)
                .frame(width: 80, height: 12)
                .contentShape(Rectangle())
                .gesture(
                    DragGesture()
                        .onEnded { value in
                            if value.translation.height > 60 { onDismiss() }
                        }
                )
        }
        .onAppear {
            loader.load()
        }
    }

    private func item(title: String, systemImage: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            VStack(spacing: 8) {
                Image(systemName: systemImage)
                    .font(.system(size: 26, weight: .medium))
                    .frame(height: 34)
                Text(title)
                    .font(.caption)
            }
            .frame(maxWidth: .infinity)
            .padding(.vertical, 18)
            .background(AppTheme.card(colorScheme), in: RoundedRectangle(cornerRadius: 18, style: .continuous))
            .foregroundStyle(.primary)
        }
        .buttonStyle(.plain)
    }

    private func row(icon: String, title: String, action: @escaping () -> Void, chevron: Bool = false) -> some View {
        Button(action: action) {
            HStack(spacing: 14) {
                Image(systemName: icon).font(.system(size: 17, weight: .medium)).frame(width: 24)
                Text(title).font(.body)
                Spacer()
                if chevron {
                    Image(systemName: "chevron.right").font(.footnote).foregroundStyle(.secondary)
                }
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 14)
            .contentShape(Rectangle())
            .foregroundStyle(.primary)
        }
        .buttonStyle(.plain)
    }
}
