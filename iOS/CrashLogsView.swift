import SwiftUI
import UIKit

struct CrashLogsView: View {
    @Environment(\.colorScheme) private var colorScheme
    @State private var files: [URL] = []

    var body: some View {
        List {
            if files.isEmpty {
                Text("暂时没有崩溃日志").foregroundStyle(.secondary)
            }
            ForEach(files, id: \.self) { url in
                NavigationLink {
                    CrashLogDetailView(url: url)
                } label: {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(url.lastPathComponent).font(.subheadline)
                        Text((try? String(contentsOf: url, encoding: .utf8))?.components(separatedBy: "\n").first ?? "")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                            .lineLimit(1)
                    }
                }
            }
            .onDelete { idx in
                for i in idx { try? FileManager.default.removeItem(at: files[i]) }
                reload()
            }
            if !files.isEmpty {
                Button("清空全部", role: .destructive) {
                    CrashLogger.shared.deleteAll()
                    reload()
                }
            }
        }
        .captureColorSchemeBackground()
        .navigationTitle("崩溃日志")
        .navigationBarTitleDisplayMode(.inline)
        .onAppear { reload() }
    }

    private func reload() {
        files = CrashLogger.shared.logFiles()
    }
}

struct CrashLogDetailView: View {
    let url: URL
    @Environment(\.colorScheme) private var colorScheme
    @State private var text = ""

    var body: some View {
        ScrollView {
            Text(text)
                .font(.system(size: 12, design: .monospaced))
                .textSelection(.enabled)
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding()
        }
        .captureColorSchemeBackground()
        .navigationTitle(url.lastPathComponent)
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                ShareLink(item: url) {
                    Image(systemName: "square.and.arrow.up")
                }
            }
        }
        .onAppear {
            text = (try? String(contentsOf: url, encoding: .utf8)) ?? "读取失败"
        }
    }
}
