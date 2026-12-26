import SwiftUI
#if os(iOS)
import UIKit
#endif

struct MarkdownBlock: Identifiable {
    enum Kind {
        case paragraph(String)
        case heading(Int, String)
        case code(String, String)
        case bullet([String])
        case ordered([String])
        case quote(String)
        case rule
        case table([String], [[String]])
    }
    let id: Int
    let kind: Kind
}

private func splitTableRow(_ line: String) -> [String] {
    var t = line.trimmingCharacters(in: .whitespaces)
    if t.hasPrefix("|") { t.removeFirst() }
    if t.hasSuffix("|") { t.removeLast() }
    return t.components(separatedBy: "|").map { $0.trimmingCharacters(in: .whitespaces) }
}

func parseMarkdownBlocks(_ text: String) -> [MarkdownBlock] {
    var blocks: [MarkdownBlock] = []
    let lines = text.components(separatedBy: "\n")
    var i = 0

    func add(_ kind: MarkdownBlock.Kind) {
        blocks.append(MarkdownBlock(id: blocks.count, kind: kind))
    }

    var paragraph: [String] = []
    func flushParagraph() {
        if !paragraph.isEmpty {
            let joined = paragraph.joined(separator: "\n")
            if !joined.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                add(.paragraph(joined))
            }
            paragraph = []
        }
    }

    while i < lines.count {
        let line = lines[i]
        let trimmed = line.trimmingCharacters(in: .whitespaces)

        if trimmed.hasPrefix("```") {
            flushParagraph()
            let lang = String(trimmed.dropFirst(3)).trimmingCharacters(in: .whitespaces)
            var codeLines: [String] = []
            i += 1
            while i < lines.count && !lines[i].trimmingCharacters(in: .whitespaces).hasPrefix("```") {
                codeLines.append(lines[i])
                i += 1
            }
            if i < lines.count { i += 1 }
            add(.code(lang, codeLines.joined(separator: "\n")))
            continue
        }

        if line.contains("|"), i + 1 < lines.count {
            let sep = lines[i + 1].trimmingCharacters(in: .whitespaces)
            let allowed = CharacterSet(charactersIn: "|-: ")
            if sep.contains("-"), sep.unicodeScalars.allSatisfy({ allowed.contains($0) }) {
                flushParagraph()
                let headers = splitTableRow(line)
                var rows: [[String]] = []
                i += 2
                while i < lines.count {
                    let l = lines[i]
                    let lt = l.trimmingCharacters(in: .whitespaces)
                    if !lt.isEmpty, l.contains("|") {
                        rows.append(splitTableRow(l))
                        i += 1
                    } else {
                        break
                    }
                }
                add(.table(headers, rows))
                continue
            }
        }

        if trimmed.hasPrefix("#") {
            var level = 0
            for ch in trimmed {
                if ch == "#" { level += 1 } else { break }
            }
            if level >= 1 && level <= 6 {
                let rest = trimmed.dropFirst(level)
                if rest.hasPrefix(" ") {
                    flushParagraph()
                    add(.heading(level, String(rest.dropFirst())))
                    i += 1
                    continue
                }
            }
        }

        if trimmed == "---" || trimmed == "***" || trimmed == "___" {
            flushParagraph()
            add(.rule)
            i += 1
            continue
        }

        if trimmed.hasPrefix("> ") || trimmed == ">" {
            flushParagraph()
            var quote: [String] = []
            while i < lines.count {
                let t = lines[i].trimmingCharacters(in: .whitespaces)
                if t.hasPrefix("> ") {
                    quote.append(String(t.dropFirst(2)))
                } else if t == ">" {
                    quote.append("")
                } else {
                    break
                }
                i += 1
            }
            add(.quote(quote.joined(separator: "\n")))
            continue
        }

        if let range = line.range(of: #"^\s*[-*+]\s+"#, options: .regularExpression) {
            flushParagraph()
            var items: [String] = []
            while i < lines.count {
                let l = lines[i]
                if let r = l.range(of: #"^\s*[-*+]\s+"#, options: .regularExpression) {
                    items.append(String(l[r.upperBound...]))
                    i += 1
                } else {
                    break
                }
            }
            add(.bullet(items))
            continue
        }

        if let range = line.range(of: #"^\s*\d+[.)]\s+"#, options: .regularExpression) {
            flushParagraph()
            var items: [String] = []
            while i < lines.count {
                let l = lines[i]
                if let r = l.range(of: #"^\s*\d+[.)]\s+"#, options: .regularExpression) {
                    items.append(String(l[r.upperBound...]))
                    i += 1
                } else {
                    break
                }
            }
            add(.ordered(items))
            continue
        }

        if trimmed.isEmpty {
            flushParagraph()
            i += 1
            continue
        }

        paragraph.append(line)
        i += 1
    }
    flushParagraph()
    return blocks
}

struct MarkdownContentView: View {
    let text: String
    /// 是否撑满可用宽度；用户气泡传 false 让气泡贴合内容、靠右显示。
    var fillWidth: Bool = true

    private var blocks: [MarkdownBlock] {
        parseMarkdownBlocks(renderMath(in: text))
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            ForEach(blocks) { block in
                switch block.kind {
                case .paragraph(let s):
                    Text(s.markdownAttributed)
                        .watchSafeTextSelection()
                        .frame(maxWidth: fillWidth ? .infinity : nil, alignment: .leading)
                case .heading(let level, let s):
                    Text(s.markdownAttributed)
                        .font(headingFont(level))
                        .fontWeight(.semibold)
                        .frame(maxWidth: fillWidth ? .infinity : nil, alignment: .leading)
                case .code(let lang, let code):
                    VStack(alignment: .leading, spacing: 4) {
                        HStack {
                            if !lang.isEmpty {
                                Text(lang).font(.caption2).foregroundStyle(.secondary)
                            }
                            Spacer()
                            #if os(iOS)
                            Button {
                                UIPasteboard.general.string = code
                            } label: {
                                Image(systemName: "doc.on.doc")
                                    .font(.caption)
                                    .foregroundStyle(.secondary)
                            }
                            .buttonStyle(.plain)
                            #endif
                        }
                        ScrollView(.horizontal, showsIndicators: false) {
                            Text(code)
                                .font(.system(size: 13, design: .monospaced))
                                .watchSafeTextSelection()
                        }
                    }
                    .padding(10)
                    .frame(maxWidth: fillWidth ? .infinity : nil, alignment: .leading)
                    .background(Color.gray.opacity(0.12), in: RoundedRectangle(cornerRadius: 10, style: .continuous))
                case .bullet(let items):
                    VStack(alignment: .leading, spacing: 4) {
                        ForEach(Array(items.enumerated()), id: \.offset) { _, item in
                            HStack(alignment: .top, spacing: 6) {
                                Text("•")
                                Text(item.markdownAttributed)
                            }
                        }
                    }
                case .ordered(let items):
                    VStack(alignment: .leading, spacing: 4) {
                        ForEach(Array(items.enumerated()), id: \.offset) { idx, item in
                            HStack(alignment: .top, spacing: 6) {
                                Text("\(idx + 1).")
                                Text(item.markdownAttributed)
                            }
                        }
                    }
                case .quote(let s):
                    HStack(spacing: 8) {
                        Rectangle()
                            .fill(Color.gray.opacity(0.4))
                            .frame(width: 3)
                        Text(s.markdownAttributed)
                            .foregroundStyle(.secondary)
                    }
                case .rule:
                    Divider()
                case .table(let headers, let rows):
                    ScrollView(.horizontal, showsIndicators: false) {
                        Grid(alignment: .leading, horizontalSpacing: 14, verticalSpacing: 6) {
                            GridRow {
                                ForEach(Array(headers.enumerated()), id: \.offset) { _, h in
                                    Text(h.markdownAttributed).fontWeight(.semibold)
                                }
                            }
                            Divider()
                            ForEach(Array(rows.enumerated()), id: \.offset) { _, row in
                                GridRow {
                                    ForEach(Array(row.enumerated()), id: \.offset) { _, cell in
                                        Text(cell.markdownAttributed)
                                    }
                                }
                            }
                        }
                        .padding(8)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(Color.gray.opacity(0.08), in: RoundedRectangle(cornerRadius: 10, style: .continuous))
                }
            }
        }
        .frame(maxWidth: fillWidth ? .infinity : nil, alignment: .leading)
    }

    private func headingFont(_ level: Int) -> Font {
        switch level {
        case 1: return .title2
        case 2: return .title3
        case 3: return .headline
        case 4: return .subheadline
        default: return .footnote
        }
    }
}

private extension View {
    /// textSelection 在 watchOS 上不可用，只在 iOS 等平台启用。
    @ViewBuilder
    func watchSafeTextSelection() -> some View {
        #if os(watchOS)
        self
        #else
        self.textSelection(.enabled)
        #endif
    }
}
