import Foundation

struct SkillTarget: Identifiable, Codable, Hashable {
    var id: String
    var name: String
    var path: String
    var isBuiltIn: Bool
    var icon: String
    var brand: AgentBrandKind?
    var isDetected: Bool = true
    var detectionNote: String = ""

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
    case linked              // Symlink pointing to canonical store
    case linkedOther(String) // Symlink pointing somewhere else
    case broken(String)      // Broken / dangling symlink
    case independent         // Real directory (not a symlink)
    case missing             // Not present
}

enum SkillFilter: String, CaseIterable, Identifiable {
    case all
    case linked
    case unlinked
    case uncollected
    case conflicts

    var id: String { rawValue }
}

enum SkillTemplate: String, CaseIterable, Identifiable {
    case basic
    case withScripts
    case full

    var id: String { rawValue }
}

struct SkillConflict: Identifiable, Hashable {
    enum Kind: Hashable {
        case independentCopy
        case brokenLink(String)
        case externalLink(String)
    }

    var id: String { "\(target.id):\(skillName)" }
    var skillName: String
    var canonicalFolderURL: URL
    var target: SkillTarget
    var targetEntryURL: URL
    var kind: Kind
}

struct SkillValidationIssue: Identifiable, Hashable {
    enum Severity: Hashable {
        case warning
        case error
    }

    var id: String { "\(severity):\(message)" }
    var severity: Severity
    var message: String
}

struct SkillItem: Identifiable, Hashable {
    var id: String
    var name: String
    var description: String
    var folderURL: URL
    var skillFileURL: URL
    var isCanonical: Bool
    var sourceTargetName: String
    var sourceBrand: AgentBrandKind?
    var extraFiles: [String]
    var lastModified: Date?
    var targetStates: [String: LinkState]
    var rawContent: String = ""

    var activeLinkCount: Int {
        targetStates.values.filter {
            if case .linked = $0 { return true }
            return false
        }.count
    }

    var hasConflict: Bool {
        targetStates.values.contains { state in
            switch state {
            case .independent, .broken:
                return true
            case .linked, .linkedOther, .missing:
                return false
            }
        }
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

    static func validate(content: String, expectedSlug: String, chinese: Bool) -> [SkillValidationIssue] {
        var issues: [SkillValidationIssue] = []
        let lines = content.components(separatedBy: .newlines)
        guard let first = lines.first?.trimmingCharacters(in: .whitespaces), first == "---" else {
            issues.append(SkillValidationIssue(
                severity: .error,
                message: chinese ? "缺少 YAML frontmatter 起始分隔符 `---`" : "Missing opening YAML frontmatter `---`"
            ))
            return issues
        }

        var hasClosing = false
        var hasName = false
        var nameValue = ""
        var hasDescription = false
        var inDescBlock = false
        var descLines: [String] = []

        for line in lines.dropFirst() {
            let trimmed = line.trimmingCharacters(in: .whitespaces)
            if trimmed == "---" {
                hasClosing = true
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
                hasName = true
                nameValue = trimmed.dropFirst(5).trimmingCharacters(in: .whitespaces)
                    .trimmingCharacters(in: CharacterSet(charactersIn: "\"'"))
            } else if trimmed.hasPrefix("description:") {
                hasDescription = true
                let raw = trimmed.dropFirst(12).trimmingCharacters(in: .whitespaces)
                if raw == ">-" || raw == ">" || raw == "|-" || raw == "|" {
                    inDescBlock = true
                } else {
                    let cleaned = raw.trimmingCharacters(in: CharacterSet(charactersIn: "\"'"))
                    if !cleaned.isEmpty { descLines.append(cleaned) }
                }
            }
        }

        if !hasClosing {
            issues.append(SkillValidationIssue(
                severity: .error,
                message: chinese ? "YAML frontmatter 缺少结束分隔符 `---`" : "YAML frontmatter is missing closing `---`"
            ))
        }
        if !hasName || nameValue.isEmpty {
            issues.append(SkillValidationIssue(
                severity: .error,
                message: chinese ? "frontmatter 缺少 `name` 字段" : "Frontmatter is missing `name`"
            ))
        } else if nameValue != expectedSlug {
            issues.append(SkillValidationIssue(
                severity: .warning,
                message: chinese
                    ? "`name`（\(nameValue)）与目录名（\(expectedSlug)）不一致"
                    : "`name` (\(nameValue)) differs from folder name (\(expectedSlug))"
            ))
        }
        let descText = descLines.joined(separator: " ").trimmingCharacters(in: .whitespaces)
        if !hasDescription || descText.isEmpty {
            issues.append(SkillValidationIssue(
                severity: .warning,
                message: chinese ? "frontmatter 缺少 `description`（触发场景说明）" : "Frontmatter is missing `description`"
            ))
        }
        return issues
    }
}
