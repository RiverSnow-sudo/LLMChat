import SwiftUI
import UIKit
import UniformTypeIdentifiers

struct BackupView: View {
    @EnvironmentObject var store: ChatStore
    @Environment(\.colorScheme) private var colorScheme
    @State private var shareURL: URL?
    @State private var showImporter = false
    @State private var message = ""
    @State private var showShare = false

    var body: some View {
        Form {
            Section {
                Button {
                    exportBackup()
                } label: {
                    Label("导出备份", systemImage: "square.and.arrow.up")
                }
                Button {
                    showImporter = true
                } label: {
                    Label("导入备份", systemImage: "square.and.arrow.down")
                }
                if !message.isEmpty {
                    Text(message).font(.footnote).foregroundStyle(.secondary)
                }
            } header: {
                Text("备份与恢复")
            } footer: {
                Text("导出的文件包含全部对话、System Prompt、深度思考/联网搜索开关和模型记忆，不包含服务商 API Key。导入时会按对话时间合并，不会覆盖更新的本地记录。")
            }
        }
        .captureColorSchemeBackground()
        .navigationTitle("备份与恢复")
        .navigationBarTitleDisplayMode(.inline)
        .fileImporter(isPresented: $showImporter, allowedContentTypes: [.json], allowsMultipleSelection: false) { result in
            handleImport(result)
        }
        .sheet(isPresented: $showShare) {
            if let url = shareURL {
                ActivityView(items: [url])
            }
        }
    }

    private func exportBackup() {
        let payload = store.exportBackup()
        let enc = JSONEncoder()
        enc.dateEncodingStrategy = .iso8601
        enc.outputFormatting = [.prettyPrinted, .sortedKeys]
        guard let data = try? enc.encode(payload) else {
            message = "导出失败"
            return
        }
        let fmt = DateFormatter()
        fmt.dateFormat = "yyyyMMdd-HHmm"
        let name = "LLMChat-backup-\(fmt.string(from: Date())).json"
        let url = FileManager.default.temporaryDirectory.appendingPathComponent(name)
        do {
            try data.write(to: url, options: .atomic)
            shareURL = url
            message = "已生成备份：\(store.conversations.count) 条对话"
            showShare = true
        } catch {
            message = "导出失败：\(error.localizedDescription)"
        }
    }

    private func handleImport(_ result: Result<[URL], Error>) {
        switch result {
        case .success(let urls):
            guard let url = urls.first else { return }
            let scoped = url.startAccessingSecurityScopedResource()
            defer { if scoped { url.stopAccessingSecurityScopedResource() } }
            do {
                let data = try Data(contentsOf: url)
                let dec = JSONDecoder()
                dec.dateDecodingStrategy = .iso8601
                let payload = try dec.decode(BackupPayload.self, from: data)
                let added = store.importBackup(payload)
                message = "已导入 \(added) 条新对话，共 \(store.conversations.count) 条"
            } catch {
                message = "导入失败：\(error.localizedDescription)"
            }
        case .failure(let e):
            message = "读取失败：\(e.localizedDescription)"
        }
    }
}
