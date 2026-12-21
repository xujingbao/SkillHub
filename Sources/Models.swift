import Foundation

struct SkillTarget: Identifiable, Codable, Hashable {
    var id: String
    var name: String
    var path: String
    var isBuiltIn: Bool
    var icon: String

    var expandedURL: URL {
        URL(fileURLWithPath: (path as NSString).expandingTildeInPath, isDirectory: true)
    }

    var shortPath: String {
        let home = FileManager.default.homeDirectoryForCurrentUser.path
        if path.hasPrefix(home) {
            return "~" + path.dropFirst(home.count)
        }
        return path
    }
}

enum LinkState: Equatable, Hashable {
    case linked        // Symlink pointing to canonical store
    case linkedOther(String) // Symlink pointing somewhere else
    case independent   // Real directory (not a symlink)
    case missing       // Not present
}

struct SkillItem: Identifiable, Hashable {
    var id: String { name }
    var name: String
    var description: String
    var folderURL: URL
    var skillFileURL: URL
    var isCanonical: Bool          // Lives in ~/.agents_skills/<name>
    var sourceTargetName: String   // e.g. "统一库" or "Antigravity"
    var extraFiles: [String]       // Companion files/folders beside SKILL.md
    var lastModified: Date?
    var targetStates: [String: LinkState] // target.id -> LinkState

    var activeLinkCount: Int {
        targetStates.values.filter {
            if case .linked = $0 { return true }
            return false
        }.count
    }

    var displayTitle: String {
        name
    }
}

struct FrontmatterParser {
    static func parse(content: String, fallbackName: String) -> (name: String, description: String) {
        let lines = content.components(separatedBy: .newlines)
        guard let first = lines.first?.trimmingCharacters(in: .whitespaces), first == "---" else {
            return (fallbackName, "")
        }

        var name = fallbackName
        var description = ""
        var inDescBlock = false
        var descLines: [String] = []

        for line in lines.dropFirst() {
            let trimmed = line.trimmingCharacters(in: .whitespaces)
            if trimmed == "---" {
                break
            }
            if inDescBlock {
                if line.hasPrefix("  ") || line.hasPrefix("\t") || trimmed.isEmpty {
                    if !trimmed.isEmpty { descLines.append(trimmed) }
                    continue
                } else {
                    inDescBlock = false
                }
            }
            if trimmed.hasPrefix("name:") {
                let raw = trimmed.dropFirst(5).trimmingCharacters(in: .whitespaces)
                let cleaned = raw.trimmingCharacters(in: CharacterSet(charactersIn: "\"'"))
                if !cleaned.isEmpty { name = cleaned }
            } else if trimmed.hasPrefix("description:") {
                let raw = trimmed.dropFirst(12).trimmingCharacters(in: .whitespaces)
                if raw == ">-" || raw == ">" || raw == "|-" || raw == "|" {
                    inDescBlock = true
                } else {
                    let cleaned = raw.trimmingCharacters(in: CharacterSet(charactersIn: "\"'"))
                    if !cleaned.isEmpty { descLines.append(cleaned) }
                }
            }
        }

        description = descLines.joined(separator: " ").trimmingCharacters(in: .whitespaces)
        return (name, description)
    }
}
