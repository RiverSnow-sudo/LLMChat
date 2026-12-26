import SwiftUI

struct SideQuestionView: View {
    @EnvironmentObject var store: ChatStore
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.dismiss) private var dismiss
    let conversationID: UUID
    @State private var input = ""
    @State private var answer = ""
    @State private var streaming = false
    @State private var error: String?

    var body: some View {
        VStack(spacing: 0) {
            HStack {
                Spacer()
                Text("旁支提问").font(.headline)
                Spacer()
            }
            .overlay(alignment: .trailing) {
                Button {
                    dismiss()
                } label: {
                    Image(systemName: "xmark")
                        .font(.headline)
                        .padding(10)
                        .background(Color(.systemGray6), in: Circle())
                }
                .buttonStyle(.plain)
            }
            .padding(.horizontal)
            .padding(.top, 12)

            Text("问一个旁支问题：会根据目前的对话回答，不会写进聊天记录。")
                .font(.footnote)
                .foregroundStyle(.secondary)
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.horizontal)
                .padding(.top, 16)

            ScrollView {
                VStack(alignment: .leading, spacing: 12) {
                    if answer.isEmpty, !streaming, error == nil {
                        Spacer(minLength: 0)
                    }
                    if streaming, answer.isEmpty {
                        ProgressView()
                    }
                    if !answer.isEmpty {
                        MarkdownContentView(text: answer)
                            .frame(maxWidth: .infinity, alignment: .leading)
                    }
                    if let error {
                        Text(error)
                            .font(.footnote)
                            .foregroundStyle(.red)
                    }
                }
                .padding()
            }
            .scrollDismissesKeyboard(.immediately)

            Divider()
            HStack(spacing: 8) {
                TextField("旁支提问", text: $input, axis: .vertical)
                    .lineLimit(1...4)
                    .textFieldStyle(.plain)
                    .modifier(GlassPillModifier())
                Button {
                    ask()
                } label: {
                    Image(systemName: "arrow.up")
                        .font(.headline)
                }
                .disabled(input.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty || streaming)
                .modifier(GlassButtonModifier())
            }
            .padding(12)
        }
        .background(AppTheme.background(colorScheme).ignoresSafeArea())
        .navigationBarTitleDisplayMode(.inline)
    }

    private func ask() {
        let q = input.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !q.isEmpty, !streaming else { return }
        input = ""
        answer = ""
        error = nil
        streaming = true
        Task { @MainActor in
            do {
                for try await delta in store.streamSideQuestion(q, conversationID: conversationID) {
                    if let c = delta.content { answer += c }
                }
            } catch {
                self.error = error.localizedDescription
            }
            streaming = false
        }
    }
}
