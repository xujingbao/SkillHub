import AppKit
import SwiftUI

enum SkillFileKind: Equatable {
    case markdown
    case textCode(language: String)
    case image
    case binary
}

struct SkillFileNode: Identifiable, Hashable {
    var id: String { url.standardizedFileURL.path }
    let name: String
    let relativePath: String
    let url: URL
    let isDirectory: Bool
    let fileSize: Int64
    var children: [SkillFileNode]?

    var kind: SkillFileKind {
        if isDirectory { return .binary }
        let ext = url.pathExtension.lowercased()
        let lowerName = name.lowercased()
        if ext == "md" || ext == "markdown" || ext == "mdc" {
            return .markdown
        }
        if ["png", "jpg", "jpeg", "gif", "webp", "svg", "icns", "tiff", "bmp", "ico"].contains(ext) {
            return .image
        }
        let codeMap: [String: String] = [
            "py": "python", "sh": "bash", "bash": "bash", "zsh": "zsh",
            "js": "javascript", "mjs": "javascript", "cjs": "javascript",
            "ts": "typescript", "tsx": "tsx", "jsx": "jsx",
            "json": "json", "jsonc": "json", "jsonl": "json",
            "yml": "yaml", "yaml": "yaml", "toml": "toml", "ini": "ini", "conf": "conf",
            "html": "html", "htm": "html", "css": "css", "scss": "scss",
            "swift": "swift", "go": "go", "rs": "rust", "java": "java", "kt": "kotlin",
            "c": "c", "cpp": "cpp", "h": "c", "m": "objc", "cs": "csharp",
            "sql": "sql", "lua": "lua", "rb": "ruby", "php": "php", "xml": "xml", "plist": "xml",
            "txt": "text", "env": "env", "gitignore": "text", "dockerfile": "dockerfile", "makefile": "makefile"
        ]
        if let lang = codeMap[ext] {
            return .textCode(language: lang)
        }
        if ["dockerfile", "makefile", "license", "readme"].contains(lowerName) || lowerName.hasPrefix(".") {
            return .textCode(language: "text")
        }
        // Heuristic: small UTF-8 readable file without extension
        if ext.isEmpty && fileSize < 512_000,
           let data = try? Data(contentsOf: url, options: .mappedIfSafe),
           !data.contains(0),
           String(data: data, encoding: .utf8) != nil {
            return .textCode(language: "text")
        }
        return .binary
    }

    var iconName: String {
        if isDirectory { return "folder.fill" }
        if name == "SKILL.md" { return "sparkles.rectangle.stack.fill" }
        switch kind {
        case .markdown:
            return "doc.richtext.fill"
        case .image:
            return "photo.fill"
        case .textCode(let lang):
            switch lang {
            case "python", "bash", "zsh", "javascript", "typescript", "swift", "go", "rust":
                return "chevron.left.forwardslash.chevron.right"
            case "html", "css":
                return "globe"
            case "json", "yaml", "toml", "xml":
                return "curlybraces"
            default:
                return "doc.text.fill"
            }
        case .binary:
            return "doc.fill"
        }
    }

    var iconColor: Color {
        if isDirectory { return Color(red: 0.25, green: 0.62, blue: 0.96) }
        if name == "SKILL.md" { return Color(red: 0.92, green: 0.62, blue: 0.14) }
        switch kind {
        case .markdown: return .indigo
        case .image: return .pink
        case .textCode(let lang):
            switch lang {
            case "python", "bash", "zsh": return .green
            case "json", "yaml", "toml": return .orange
            case "html", "css": return .cyan
            default: return .secondary
            }
        case .binary: return .secondary
        }
    }

    var formattedSize: String {
        if isDirectory {
            let count = children?.count ?? 0
            return "\(count)"
        }
        return ByteCountFormatter.string(fromByteCount: fileSize, countStyle: .file)
    }

    static func buildTree(rootURL: URL) -> [SkillFileNode] {
        let rootStd = rootURL.standardizedFileURL.path
        return scanDirectory(url: rootURL, rootPath: rootStd, depth: 0)
    }

    private static func scanDirectory(url: URL, rootPath: String, depth: Int) -> [SkillFileNode] {
        guard depth < 6 else { return [] }
        let fm = FileManager.default
        guard let contents = try? fm.contentsOfDirectory(
            at: url,
            includingPropertiesForKeys: [.isDirectoryKey, .fileSizeKey],
            options: []
        ) else {
            return []
        }

        var nodes: [SkillFileNode] = []
        for itemURL in contents {
            let name = itemURL.lastPathComponent
            if name == ".DS_Store" || name == ".git" || name.hasPrefix("._") || name == "__pycache__" || name == "node_modules" {
                continue
            }
            var isDirObj: ObjCBool = false
            guard fm.fileExists(atPath: itemURL.path, isDirectory: &isDirObj) else { continue }
            let isDir = isDirObj.boolValue

            let stdPath = itemURL.standardizedFileURL.path
            let rel: String
            if stdPath.hasPrefix(rootPath + "/") {
                rel = String(stdPath.dropFirst(rootPath.count + 1))
            } else {
                rel = name
            }

            let size = (try? itemURL.resourceValues(forKeys: [.fileSizeKey]).fileSize).map(Int64.init) ?? 0
            let kids: [SkillFileNode]? = isDir ? scanDirectory(url: itemURL, rootPath: rootPath, depth: depth + 1) : nil

            nodes.append(
                SkillFileNode(
                    name: name,
                    relativePath: rel,
                    url: itemURL,
                    isDirectory: isDir,
                    fileSize: size,
                    children: kids
                )
            )
        }

        nodes.sort { a, b in
            // Pin SKILL.md at the very top of root
            if depth == 0 {
                if a.name == "SKILL.md" && b.name != "SKILL.md" { return true }
                if b.name == "SKILL.md" && a.name != "SKILL.md" { return false }
            }
            if a.isDirectory != b.isDirectory {
                return a.isDirectory && !b.isDirectory
            }
            return a.name.localizedStandardCompare(b.name) == .orderedAscending
        }
        return nodes
    }
}

struct SkillFileTreeView: View {
    let rootURL: URL
    let nodes: [SkillFileNode]
    @Binding var selectedURL: URL
    let chinese: Bool
    let onReveal: (URL) -> Void
    let onOpenExternal: (URL) -> Void
    let onCreateItem: (URL, Bool) -> Void
    let onRenameItem: (URL) -> Void
    let onDeleteItem: (URL) -> Void

    var body: some View {
        VStack(spacing: 0) {
            HStack(spacing: 6) {
                Text(chinese ? "文件" : "FILES")
                    .font(.caption2.weight(.semibold))
                    .foregroundStyle(.secondary)
                Spacer()
                Button {
                    onCreateItem(rootURL, false)
                } label: {
                    Image(systemName: "doc.badge.plus")
                        .font(.caption)
                }
                .buttonStyle(.plain)
                .help(chinese ? "新建文件" : "New File")

                Button {
                    onCreateItem(rootURL, true)
                } label: {
                    Image(systemName: "folder.badge.plus")
                        .font(.caption)
                }
                .buttonStyle(.plain)
                .help(chinese ? "新建文件夹" : "New Folder")
            }
            .padding(.horizontal, 10)
            .padding(.vertical, 6)

            Divider()

            ScrollView {
                VStack(alignment: .leading, spacing: 2) {
                    ForEach(nodes) { node in
                        FileTreeRow(
                            node: node,
                            depth: 0,
                            selectedURL: $selectedURL,
                            chinese: chinese,
                            onReveal: onReveal,
                            onOpenExternal: onOpenExternal,
                            onCreateItem: onCreateItem,
                            onRenameItem: onRenameItem,
                            onDeleteItem: onDeleteItem
                        )
                    }
                }
                .padding(8)
            }
        }
    }
}

private struct FileTreeRow: View {
    let node: SkillFileNode
    let depth: Int
    @Binding var selectedURL: URL
    let chinese: Bool
    let onReveal: (URL) -> Void
    let onOpenExternal: (URL) -> Void
    let onCreateItem: (URL, Bool) -> Void
    let onRenameItem: (URL) -> Void
    let onDeleteItem: (URL) -> Void

    @State private var isExpanded: Bool = true

    private var isSelected: Bool {
        !node.isDirectory && selectedURL.standardizedFileURL.path == node.url.standardizedFileURL.path
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 1) {
            Button {
                if node.isDirectory {
                    withAnimation(.easeInOut(duration: 0.15)) {
                        isExpanded.toggle()
                    }
                } else {
                    selectedURL = node.url
                }
            } label: {
                HStack(spacing: 5) {
                    if node.isDirectory {
                        Image(systemName: isExpanded ? "chevron.down" : "chevron.right")
                            .font(.system(size: 9, weight: .bold))
                            .foregroundStyle(.secondary)
                            .frame(width: 10)
                    } else {
                        Color.clear.frame(width: 10, height: 10)
                    }

                    Image(systemName: node.iconName)
                        .font(.system(size: 12))
                        .foregroundStyle(isSelected ? Color.white : node.iconColor)
                        .frame(width: 15)

                    Text(node.name)
                        .font(.system(size: 12.5, weight: node.name == "SKILL.md" ? .semibold : .regular))
                        .foregroundStyle(isSelected ? Color.white : Color.primary)
                        .lineLimit(1)
                        .truncationMode(.middle)

                    Spacer(minLength: 4)

                    Text(node.formattedSize)
                        .font(.system(size: 10, design: .monospaced))
                        .foregroundStyle(isSelected ? Color.white.opacity(0.82) : Color.secondary.opacity(0.75))
                }
                .padding(.leading, CGFloat(depth) * 13)
                .padding(.horizontal, 6)
                .padding(.vertical, 5)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(
                    RoundedRectangle(cornerRadius: 6)
                        .fill(isSelected ? Color.accentColor : Color.clear)
                )
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .contextMenu {
                if node.isDirectory {
                    Button(chinese ? "在此新建文件…" : "New File Here…") {
                        onCreateItem(node.url, false)
                    }
                    Button(chinese ? "在此新建文件夹…" : "New Folder Here…") {
                        onCreateItem(node.url, true)
                    }
                    Divider()
                }
                Button(chinese ? "在访达中显示" : "Show in Finder") {
                    onReveal(node.url)
                }
                if !node.isDirectory {
                    Button(chinese ? "用默认应用打开" : "Open with Default App") {
                        onOpenExternal(node.url)
                    }
                }
                if node.name != "SKILL.md" {
                    Divider()
                    Button(chinese ? "重命名…" : "Rename…") {
                        onRenameItem(node.url)
                    }
                    Button(chinese ? "移至废纸篓" : "Move to Trash", role: .destructive) {
                        onDeleteItem(node.url)
                    }
                }
                Divider()
                Button(chinese ? "复制相对路径" : "Copy Relative Path") {
                    NSPasteboard.general.clearContents()
                    NSPasteboard.general.setString(node.relativePath, forType: .string)
                }
                Button(chinese ? "复制完整路径" : "Copy Full Path") {
                    NSPasteboard.general.clearContents()
                    NSPasteboard.general.setString(node.url.path, forType: .string)
                }
            }

            if node.isDirectory, isExpanded, let children = node.children {
                ForEach(children) { child in
                    FileTreeRow(
                        node: child,
                        depth: depth + 1,
                        selectedURL: $selectedURL,
                        chinese: chinese,
                        onReveal: onReveal,
                        onOpenExternal: onOpenExternal,
                        onCreateItem: onCreateItem,
                        onRenameItem: onRenameItem,
                        onDeleteItem: onDeleteItem
                    )
                }
            }
        }
        .onAppear {
            if depth >= 2 { isExpanded = false }
        }
    }
}
