import SwiftUI
struct ModelPickerView: View {
    @EnvironmentObject var store: ChatStore
    @Environment(\.dismiss) private var dismiss
    @Environment(\.colorScheme) private var colorScheme
    var body: some View {
        List {
            if store.providers.isEmpty {
                Text("请先在设置里添加服务商并填写 API Key")
                    .foregroundStyle(.secondary)
            }
            ForEach(store.providers) { p in
                Section(p.name) {
                    if p.models.isEmpty {
                        Text("暂无模型，请在设置里获取或手动填写")
                            .font(.caption).foregroundStyle(.secondary)
                    }
                    ForEach(p.models, id: \.self) { m in
                        Button {
                            store.selectedProviderID = p.id
                            store.selectedModel = m
                            store.persist()
                            store.syncSettings()
                            dismiss()
                        } label: {
                            HStack {
                                Text(m)
                                Spacer()
                                if store.selectedProviderID == p.id && store.selectedModel == m {
                                    Image(systemName: "checkmark")
                                }
                            }
                        }
                        .foregroundStyle(.primary)
                    }
                }
            }
        }
        .captureColorSchemeBackground()
        .navigationTitle("选择模型")
    }
}
