import AppKit
import SwiftUI

struct ParsedMarkdownDoc {
    var frontmatter: [(key: String, value: String)]
    var blocks: [MarkdownBlock]
}

enum MarkdownBlock: Identifiable {
    case heading(id: Int, level: Int, text: String)
    case paragraph(id: Int, text: String)
    case codeBlock(id: Int, language: String, code: String)
    case listItem(id: Int, indent: Int, marker: String, text: String)
    case blockquote(id: Int, alertKind: String?, text: String)
    case table(id: Int, headers: [String], rows: [[String]])
    case divider(id: Int)

    var id: Int {
        switch self {
        case .heading(let id, _, _),
             .paragraph(let id, _),
             .codeBlock(let id, _, _),
             .listItem(let id, _, _, _),
             .blockquote(let id, _, _),
             .table(let id, _, _),
             .divider(let id):
            return id
        }
    }
}

enum MarkdownDocumentParser {
    static func parse(_ raw: String) -> ParsedMarkdownDoc {
        var lines = raw.replacingOccurrences(of: "\r\n", with: "\n").components(separatedBy: "\n")
        var fmPairs: [(String, String)] = []

        // 1. Extract YAML frontmatter if present at line 0
        if lines.first?.trimmingCharacters(in: .whitespaces) == "---" {
            if let endIdx = lines.dropFirst().firstIndex(where: { $0.trimmingCharacters(in: .whitespaces) == "---" }) {
                let yamlLines = Array(lines[1..<endIdx])
                fmPairs = parseFrontmatterPairs(yamlLines)
                lines = Array(lines[(endIdx + 1)...])
            }
        }

        // 2. Parse Markdown blocks
        var blocks: [MarkdownBlock] = []
        var nextID = 1
        var i = 0

        while i < lines.count {
            let line = lines[i]
            let trimmed = line.trimmingCharacters(in: .whitespaces)

            if trimmed.isEmpty {
                i += 1
                continue
            }

            // Fenced code block (``` or ````)
            if trimmed.hasPrefix("```") {
                let fencePrefix = String(trimmed.prefix(while: { $0 == "`" }))
                let lang = String(trimmed.dropFirst(fencePrefix.count)).trimmingCharacters(in: .whitespaces)
                var codeLines: [String] = []
                i += 1
                while i < lines.count {
                    let cl = lines[i]
                    if cl.trimmingCharacters(in: .whitespaces).hasPrefix(fencePrefix) {
                        i += 1
                        break
                    }
                    codeLines.append(cl)
                    i += 1
                }
                blocks.append(.codeBlock(id: nextID, language: lang, code: codeLines.joined(separator: "\n")))
                nextID += 1
                continue
            }

            // Horizontal divider
            if (trimmed == "---" || trimmed == "***" || trimmed == "___") {
                blocks.append(.divider(id: nextID))
                nextID += 1
                i += 1
                continue
            }

            // Heading (# .. ######)
            if trimmed.hasPrefix("#") {
                let hashes = trimmed.prefix(while: { $0 == "#" })
                let rest = trimmed.dropFirst(hashes.count)
                if hashes.count <= 6, rest.first == " " {
                    blocks.append(.heading(id: nextID, level: hashes.count, text: rest.trimmingCharacters(in: .whitespaces)))
                    nextID += 1
                    i += 1
                    continue
                }
            }

            // Markdown Table
            if trimmed.contains("|"), i + 1 < lines.count {
                let sepLine = lines[i + 1].trimmingCharacters(in: .whitespaces)
                if isTableSeparator(sepLine) {
                    let headers = splitTableRow(trimmed)
                    var rows: [[String]] = []
                    i += 2
                    while i < lines.count {
                        let rl = lines[i].trimmingCharacters(in: .whitespaces)
                        if rl.isEmpty || !rl.contains("|") { break }
                        rows.append(splitTableRow(rl))
                        i += 1
                    }
                    if !headers.isEmpty {
                        blocks.append(.table(id: nextID, headers: headers, rows: rows))
                        nextID += 1
                        continue
                    }
                }
            }

            // Blockquote / GitHub Alert
            if trimmed.hasPrefix(">") {
                var quoteLines: [String] = []
                while i < lines.count {
                    let ql = lines[i].trimmingCharacters(in: .whitespaces)
                    guard ql.hasPrefix(">") else { break }
                    var content = String(ql.dropFirst())
                    if content.hasPrefix(" ") { content.removeFirst() }
                    quoteLines.append(content)
                    i += 1
                }
                var alertKind: String? = nil
                if let first = quoteLines.first {
                    for tag in ["[!NOTE]", "[!TIP]", "[!IMPORTANT]", "[!WARNING]", "[!CAUTION]"] {
                        if first.uppercased().hasPrefix(tag) {
                            alertKind = tag.trimmingCharacters(in: CharacterSet(charactersIn: "[!]"))
                            let remainder = String(first.dropFirst(tag.count)).trimmingCharacters(in: .whitespaces)
                            if remainder.isEmpty {
                                quoteLines.removeFirst()
                            } else {
                                quoteLines[0] = remainder
                            }
                            break
                        }
                    }
                }
                blocks.append(.blockquote(id: nextID, alertKind: alertKind, text: quoteLines.joined(separator: "\n")))
                nextID += 1
                continue
            }

            // Bulleted or Numbered List Item
            if let listMatch = parseListLine(line) {
                blocks.append(.listItem(id: nextID, indent: listMatch.indent, marker: listMatch.marker, text: listMatch.text))
                nextID += 1
                i += 1
                continue
            }

            // Paragraph (merge consecutive plain lines)
            var paraLines: [String] = [trimmed]
            i += 1
            while i < lines.count {
                let nl = lines[i]
                let nt = nl.trimmingCharacters(in: .whitespaces)
                if nt.isEmpty || nt.hasPrefix("#") || nt.hasPrefix("```") || nt.hasPrefix(">")
                    || nt == "---" || nt == "***" || parseListLine(nl) != nil
                    || (nt.contains("|") && i + 1 < lines.count && isTableSeparator(lines[i + 1].trimmingCharacters(in: .whitespaces))) {
                    break
                }
                paraLines.append(nt)
                i += 1
            }
            blocks.append(.paragraph(id: nextID, text: paraLines.joined(separator: " ")))
            nextID += 1
        }

        return ParsedMarkdownDoc(frontmatter: fmPairs, blocks: blocks)
    }

    private static func parseFrontmatterPairs(_ lines: [String]) -> [(String, String)] {
        var result: [(String, String)] = []
        var currentKey: String?
        var blockLines: [String] = []

        func flush() {
            if let key = currentKey {
                let val = blockLines.joined(separator: " ").trimmingCharacters(in: .whitespaces)
                if !val.isEmpty {
                    result.append((key, val))
                }
            }
            currentKey = nil
            blockLines = []
        }

        for line in lines {
            let trimmed = line.trimmingCharacters(in: .whitespaces)
            if trimmed.isEmpty { continue }
            if (line.hasPrefix("  ") || line.hasPrefix("\t")), currentKey != nil {
                blockLines.append(trimmed)
                continue
            }
            if let colon = trimmed.firstIndex(of: ":") {
                flush()
                let key = String(trimmed[..<colon]).trimmingCharacters(in: .whitespaces)
                let rawVal = String(trimmed[trimmed.index(after: colon)...]).trimmingCharacters(in: .whitespaces)
                currentKey = key
                if rawVal != ">-" && rawVal != ">" && rawVal != "|-" && rawVal != "|" && !rawVal.isEmpty {
                    blockLines.append(rawVal.trimmingCharacters(in: CharacterSet(charactersIn: "\"'")))
                }
            }
        }
        flush()
        return result
    }

    private static func isTableSeparator(_ line: String) -> Bool {
        let cleaned = line.trimmingCharacters(in: CharacterSet(charactersIn: "| "))
        guard !cleaned.isEmpty, cleaned.contains("-") else { return false }
        return cleaned.allSatisfy { "-:| ".contains($0) }
    }

    private static func splitTableRow(_ line: String) -> [String] {
        var s = line.trimmingCharacters(in: .whitespaces)
        if s.hasPrefix("|") { s.removeFirst() }
        if s.hasSuffix("|") { s.removeLast() }
        return s.split(separator: "|", omittingEmptySubsequences: false)
            .map { $0.trimmingCharacters(in: .whitespaces) }
    }

    private static func parseListLine(_ line: String) -> (indent: Int, marker: String, text: String)? {
        let leadingSpaces = line.prefix(while: { $0 == " " || $0 == "\t" }).reduce(0) { acc, ch in
            acc + (ch == "\t" ? 2 : 1)
        }
        let trimmed = line.trimmingCharacters(in: .whitespaces)
        for bullet in ["- ", "* ", "+ "] {
            if trimmed.hasPrefix(bullet) {
                let rest = String(trimmed.dropFirst(2)).trimmingCharacters(in: .whitespaces)
                if rest.hasPrefix("[ ] ") {
                    return (leadingSpaces / 2, "☐", String(rest.dropFirst(4)))
                } else if rest.lowercased().hasPrefix("[x] ") {
                    return (leadingSpaces / 2, "☑", String(rest.dropFirst(4)))
                }
                return (leadingSpaces / 2, "•", rest)
            }
        }
        // Ordered list: 1. / 2)
        var digits = ""
        for ch in trimmed {
            if ch.isNumber { digits.append(ch) }
            else { break }
        }
        if !digits.isEmpty, digits.count <= 3 {
            let after = trimmed.dropFirst(digits.count)
            if after.hasPrefix(". ") || after.hasPrefix(") ") {
                return (leadingSpaces / 2, "\(digits).", String(after.dropFirst(2)).trimmingCharacters(in: .whitespaces))
            }
        }
        return nil
    }
}

struct MarkdownPreviewView: View {
    let content: String
    let chinese: Bool

    private var doc: ParsedMarkdownDoc {
        MarkdownDocumentParser.parse(content)
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 12) {
                if !doc.frontmatter.isEmpty {
                    frontmatterCard(doc.frontmatter)
                }

                ForEach(doc.blocks) { block in
                    blockView(block)
                }
            }
            .padding(18)
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .textSelection(.enabled)
        .background(Color(nsColor: .textBackgroundColor))
    }

    private func frontmatterCard(_ pairs: [(key: String, value: String)]) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 6) {
                Image(systemName: "tag.fill")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                Text(chinese ? "Skill 元数据 (Frontmatter)" : "Skill Metadata (Frontmatter)")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(.secondary)
            }
            ForEach(Array(pairs.enumerated()), id: \.offset) { _, pair in
                HStack(alignment: .top, spacing: 10) {
                    Text(pair.key)
                        .font(.system(size: 12, weight: .semibold, design: .monospaced))
                        .foregroundStyle(.secondary)
                        .frame(width: 96, alignment: .leading)
                    Text(pair.value)
                        .font(.system(size: 12.5))
                        .foregroundStyle(.primary)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
        }
        .padding(12)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Color.secondary.opacity(0.08))
        .clipShape(RoundedRectangle(cornerRadius: 8))
        .overlay(
            RoundedRectangle(cornerRadius: 8)
                .stroke(Color.secondary.opacity(0.18), lineWidth: 1)
        )
        .padding(.bottom, 4)
    }

    @ViewBuilder
    private func blockView(_ block: MarkdownBlock) -> some View {
        switch block {
        case .heading(_, let level, let text):
            VStack(alignment: .leading, spacing: 6) {
                inlineMarkdownText(text)
                    .font(headingFont(level))
                    .foregroundStyle(.primary)
                if level <= 2 {
                    Divider()
                }
            }
            .padding(.top, level == 1 ? 4 : 8)

        case .paragraph(_, let text):
            inlineMarkdownText(text)
                .font(.system(size: 13.5))
                .lineSpacing(4)
                .fixedSize(horizontal: false, vertical: true)

        case .listItem(_, let indent, let marker, let text):
            HStack(alignment: .firstTextBaseline, spacing: 7) {
                Text(marker)
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(.secondary)
                    .frame(minWidth: 14, alignment: .trailing)
                inlineMarkdownText(text)
                    .font(.system(size: 13.5))
                    .lineSpacing(3)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .padding(.leading, CGFloat(min(indent, 5)) * 16)

        case .codeBlock(_, let language, let code):
            CodeBlockCard(language: language, code: code, chinese: chinese)

        case .blockquote(_, let alertKind, let text):
            let tint = alertColor(alertKind)
            HStack(spacing: 0) {
                Rectangle()
                    .fill(tint)
                    .frame(width: 3.5)
                VStack(alignment: .leading, spacing: 4) {
                    if let alertKind {
                        Text(alertKind)
                            .font(.caption.weight(.bold))
                            .foregroundStyle(tint)
                    }
                    inlineMarkdownText(text)
                        .font(.system(size: 13))
                        .foregroundStyle(.secondary)
                        .lineSpacing(3)
                }
                .padding(.horizontal, 12)
                .padding(.vertical, 8)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(tint.opacity(0.07))
            .clipShape(RoundedRectangle(cornerRadius: 6))

        case .table(_, let headers, let rows):
            ScrollView(.horizontal, showsIndicators: true) {
                Grid(alignment: .leading, horizontalSpacing: 0, verticalSpacing: 0) {
                    GridRow {
                        ForEach(Array(headers.enumerated()), id: \.offset) { _, h in
                            inlineMarkdownText(h)
                                .font(.system(size: 12.5, weight: .semibold))
                                .padding(.horizontal, 10)
                                .padding(.vertical, 7)
                                .frame(maxWidth: .infinity, alignment: .leading)
                                .background(Color.secondary.opacity(0.13))
                        }
                    }
                    ForEach(Array(rows.enumerated()), id: \.offset) { rIdx, row in
                        Divider()
                        GridRow {
                            ForEach(0..<headers.count, id: \.self) { cIdx in
                                let cell = cIdx < row.count ? row[cIdx] : ""
                                inlineMarkdownText(cell)
                                    .font(.system(size: 12.5))
                                    .padding(.horizontal, 10)
                                    .padding(.vertical, 6)
                                    .frame(maxWidth: .infinity, alignment: .leading)
                                    .background(rIdx.isMultiple(of: 2) ? Color.clear : Color.secondary.opacity(0.04))
                            }
                        }
                    }
                }
                .clipShape(RoundedRectangle(cornerRadius: 7))
                .overlay(
                    RoundedRectangle(cornerRadius: 7)
                        .stroke(Color.secondary.opacity(0.22), lineWidth: 1)
                )
            }

        case .divider:
            Divider()
                .padding(.vertical, 4)
        }
    }

    private func inlineMarkdownText(_ raw: String) -> Text {
        let options = AttributedString.MarkdownParsingOptions(
            interpretedSyntax: .inlineOnlyPreservingWhitespace
        )
        if let attr = try? AttributedString(markdown: raw, options: options) {
            return Text(attr)
        }
        return Text(raw)
    }

    private func headingFont(_ level: Int) -> Font {
        switch level {
        case 1: return .system(size: 21, weight: .bold)
        case 2: return .system(size: 17, weight: .semibold)
        case 3: return .system(size: 14.5, weight: .semibold)
        default: return .system(size: 13.5, weight: .semibold)
        }
    }

    private func alertColor(_ kind: String?) -> Color {
        switch kind {
        case "WARNING", "CAUTION": return .orange
        case "IMPORTANT": return .purple
        case "TIP": return .green
        case "NOTE": return .blue
        default: return .secondary
        }
    }
}

struct CodeBlockCard: View {
    let language: String
    let code: String
    let chinese: Bool
    @State private var copied = false

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack {
                Text(language.isEmpty ? "text" : language)
                    .font(.system(size: 11, weight: .medium, design: .monospaced))
                    .foregroundStyle(.secondary)
                Spacer()
                Button {
                    NSPasteboard.general.clearContents()
                    NSPasteboard.general.setString(code, forType: .string)
                    copied = true
                    Task { @MainActor in
                        try? await Task.sleep(nanoseconds: 1_500_000_000)
                        copied = false
                    }
                } label: {
                    Label(
                        copied ? (chinese ? "已复制" : "Copied") : (chinese ? "复制" : "Copy"),
                        systemImage: copied ? "checkmark" : "doc.on.doc"
                    )
                    .font(.caption2)
                }
                .buttonStyle(.borderless)
                .foregroundStyle(copied ? .green : .secondary)
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 6)
            .background(Color.secondary.opacity(0.11))

            Divider()

            ScrollView(.horizontal, showsIndicators: true) {
                Text(code)
                    .font(.system(size: 12.5, design: .monospaced))
                    .lineSpacing(3)
                    .padding(12)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
        }
        .background(Color.secondary.opacity(0.06))
        .clipShape(RoundedRectangle(cornerRadius: 8))
        .overlay(
            RoundedRectangle(cornerRadius: 8)
                .stroke(Color.secondary.opacity(0.18), lineWidth: 1)
        )
    }
}
