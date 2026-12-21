import Foundation

struct AgentSpec {
    let id: String
    let zhName: String
    let enName: String
    let brand: AgentBrandKind
    let skillsRelPath: String
    let appBundles: [String]
    let cliNames: [String]
    let configProbePaths: [String]
}

enum AgentDetector {
    static let specs: [AgentSpec] = [
        AgentSpec(
            id: "antigravity-global",
            zhName: "Antigravity",
            enName: "Antigravity",
            brand: .antigravity,
            skillsRelPath: ".gemini/config/skills",
            appBundles: ["Antigravity.app", "Antigravity IDE.app"],
            cliNames: ["agy"],
            configProbePaths: [".gemini/antigravity", ".gemini/config"]
        ),
        AgentSpec(
            id: "cursor-global",
            zhName: "Cursor",
            enName: "Cursor",
            brand: .cursor,
            skillsRelPath: ".cursor/skills",
            appBundles: ["Cursor.app"],
            cliNames: ["cursor-agent", "cursor"],
            configProbePaths: [".cursor"]
        ),
        AgentSpec(
            id: "claude-global",
            zhName: "Claude Code",
            enName: "Claude Code",
            brand: .claude,
            skillsRelPath: ".claude/skills",
            appBundles: ["Claude.app"],
            cliNames: ["claude"],
            configProbePaths: [".claude", ".claude.json"]
        ),
        AgentSpec(
            id: "codex-global",
            zhName: "Codex",
            enName: "Codex",
            brand: .codex,
            skillsRelPath: ".codex/skills",
            appBundles: ["Codex.app"],
            cliNames: ["codex"],
            configProbePaths: [".codex"]
        ),
        AgentSpec(
            id: "gemini-cli-global",
            zhName: "Gemini CLI",
            enName: "Gemini CLI",
            brand: .gemini,
            skillsRelPath: ".gemini/skills",
            appBundles: [],
            cliNames: ["gemini"],
            configProbePaths: [".gemini/settings.json", ".gemini/GEMINI.md", ".gemini/skills"]
        ),
        AgentSpec(
            id: "opencode-global",
            zhName: "OpenCode",
            enName: "OpenCode",
            brand: .opencode,
            skillsRelPath: ".config/opencode/skills",
            appBundles: ["OpenCode.app"],
            cliNames: ["opencode"],
            configProbePaths: [".config/opencode"]
        ),
        AgentSpec(
            id: "deepseek-global",
            zhName: "DeepSeek Harness",
            enName: "DeepSeek Harness",
            brand: .deepseek,
            skillsRelPath: ".dsh/skills",
            appBundles: [],
            cliNames: ["dsh"],
            configProbePaths: [".dsh"]
        ),
        AgentSpec(
            id: "workbuddy-global",
            zhName: "WorkBuddy",
            enName: "WorkBuddy",
            brand: .workbuddy,
            skillsRelPath: ".workbuddy/skills",
            appBundles: ["WorkBuddy.app"],
            cliNames: ["codebuddy"],
            configProbePaths: [".workbuddy"]
        ),
        AgentSpec(
            id: "workbuddy-ai-global",
            zhName: "WorkBuddy AI",
            enName: "WorkBuddy AI",
            brand: .workbuddyAI,
            skillsRelPath: ".workbuddy-ai/skills",
            appBundles: ["WorkBuddy AI.app"],
            cliNames: [],
            configProbePaths: [".workbuddy-ai"]
        ),
        AgentSpec(
            id: "pi-global",
            zhName: "Pi",
            enName: "Pi",
            brand: .pi,
            skillsRelPath: ".pi/agent/skills",
            appBundles: [],
            cliNames: ["pi"],
            configProbePaths: [".pi"]
        ),
        AgentSpec(
            id: "trae-global",
            zhName: "TRAE",
            enName: "TRAE",
            brand: .trae,
            skillsRelPath: ".trae/skills",
            appBundles: ["Trae.app", "Trae CN.app"],
            cliNames: ["trae"],
            configProbePaths: [".trae"]
        ),
        AgentSpec(
            id: "windsurf-global",
            zhName: "Windsurf",
            enName: "Windsurf",
            brand: .windsurf,
            skillsRelPath: ".codeium/windsurf/skills",
            appBundles: ["Windsurf.app"],
            cliNames: ["windsurf"],
            configProbePaths: [".codeium/windsurf", ".windsurf"]
        ),
        AgentSpec(
            id: "copilot-global",
            zhName: "GitHub Copilot",
            enName: "GitHub Copilot",
            brand: .copilot,
            skillsRelPath: ".copilot/skills",
            appBundles: [],
            cliNames: ["github-copilot-cli", "copilot"],
            configProbePaths: [".copilot", ".config/github-copilot"]
        ),
        AgentSpec(
            id: "cline-global",
            zhName: "Cline",
            enName: "Cline",
            brand: .cline,
            skillsRelPath: ".cline/skills",
            appBundles: [],
            cliNames: ["cline"],
            configProbePaths: [".cline"]
        ),
        AgentSpec(
            id: "goose-global",
            zhName: "Goose",
            enName: "Goose",
            brand: .goose,
            skillsRelPath: ".config/goose/skills",
            appBundles: ["Goose.app"],
            cliNames: ["goose"],
            configProbePaths: [".config/goose"]
        )
    ]

    static func detectAll() -> [SkillTarget] {
        let fm = FileManager.default
        let home = fm.homeDirectoryForCurrentUser.path
        let binSearchDirs = buildBinSearchDirs(home: home)

        return specs.map { spec in
            var evidence: [String] = []

            // 1. Check /Applications & ~/Applications
            for app in spec.appBundles {
                let sysApp = "/Applications/\(app)"
                let userApp = "\(home)/Applications/\(app)"
                if fm.fileExists(atPath: sysApp) || fm.fileExists(atPath: userApp) {
                    evidence.append(app)
                    break
                }
            }

            // 2. Check CLI binaries
            for cli in spec.cliNames {
                if binSearchDirs.contains(where: { fm.isExecutableFile(atPath: "\($0)/\(cli)") }) {
                    evidence.append("CLI: \(cli)")
                    break
                }
            }

            // 3. Check config / skills directories
            for rel in spec.configProbePaths {
                let full = "\(home)/\(rel)"
                if fm.fileExists(atPath: full) {
                    evidence.append("~/\(rel)")
                    break
                }
            }

            let skillsFull = "\(home)/\(spec.skillsRelPath)"
            if evidence.isEmpty && fm.fileExists(atPath: skillsFull) {
                evidence.append("~/\(spec.skillsRelPath)")
            }

            return SkillTarget(
                id: spec.id,
                name: spec.enName,
                path: skillsFull,
                isBuiltIn: true,
                icon: "sparkles",
                brand: spec.brand,
                isDetected: !evidence.isEmpty,
                detectionNote: evidence.joined(separator: " · ")
            )
        }
    }

    static func inferBrand(forProjectPath path: String) -> AgentBrandKind? {
        let lower = path.lowercased()
        if lower.contains("/.cursor/") || lower.hasSuffix("/.cursor") { return .cursor }
        if lower.contains("/.claude/") || lower.hasSuffix("/.claude") { return .claude }
        if lower.contains("/.codex/") || lower.hasSuffix("/.codex") { return .codex }
        if lower.contains("/.gemini/config/") { return .antigravity }
        if lower.contains("/.gemini/") { return .gemini }
        if lower.contains("/.opencode/") { return .opencode }
        if lower.contains("/.dsh/") { return .deepseek }
        if lower.contains("/.workbuddy-ai/") { return .workbuddyAI }
        if lower.contains("/.workbuddy/") { return .workbuddy }
        if lower.contains("/.pi/") { return .pi }
        if lower.contains("/.trae/") { return .trae }
        if lower.contains("/.windsurf/") || lower.contains("/windsurf/") { return .windsurf }
        if lower.contains("/.copilot/") || lower.contains("/.github/") { return .copilot }
        if lower.contains("/.cline/") { return .cline }
        if lower.contains("/.goose/") { return .goose }
        return nil
    }

    private static func buildBinSearchDirs(home: String) -> [String] {
        var dirs: [String] = [
            "/opt/homebrew/bin",
            "/usr/local/bin",
            "\(home)/.local/bin",
            "\(home)/.bun/bin",
            "\(home)/.npm-global/bin",
            "\(home)/.cargo/bin",
            "\(home)/bin",
            "/usr/bin"
        ]
        if let envPath = ProcessInfo.processInfo.environment["PATH"] {
            for part in envPath.split(separator: ":").map(String.init) where !dirs.contains(part) {
                dirs.append(part)
            }
        }
        return dirs
    }
}
