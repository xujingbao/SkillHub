import Foundation
import AppKit

@MainActor
final class SkillStore: ObservableObject {
    static let defaultCanonicalURL: URL = FileManager.default.homeDirectoryForCurrentUser
        .appendingPathComponent(".agents_skills", isDirectory: true)

    @Published var canonicalURL: URL = SkillStore.defaultCanonicalURL
    @Published var targets: [SkillTarget] = []
    @Published var skills: [SkillItem] = []
    @Published var selectedSkillID: String?
    @Published var searchText: String = ""
    @Published var statusMessage: String?
    @Published var errorMessage: String?
    @Published var isShowingNewSkillSheet: Bool = false
    @Published var isShowingAddTargetSheet: Bool = false
    @Published var settingsTab: SettingsTab = .general

    @Published var showAllAgents: Bool {
        didSet {
            UserDefaults.standard.set(showAllAgents, forKey: Self.showAllAgentsKey)
        }
    }

    @Published var languageChoice: LanguageChoice {
        didSet {
            if languageChoice == .system {
                UserDefaults.standard.removeObject(forKey: Self.languageKey)
            } else {
                UserDefaults.standard.set(languageChoice.rawValue, forKey: Self.languageKey)
            }
        }
    }

    @Published var theme: ThemeChoice {
        didSet {
            theme.store()
            theme.apply()
        }
    }

    @Published var autoCheckUpdates: Bool {
        didSet {
            UserDefaults.standard.set(autoCheckUpdates, forKey: Self.autoUpdateKey)
        }
    }

    private static let customTargetsKey = "SkillHub.customTargets.v1"
    private static let canonicalPathKey = "skillhub.canonicalPath"
    private static let languageKey = "skillhub.language"
    private static let autoUpdateKey = "skillhub.autoCheckUpdates"
    private static let showAllAgentsKey = "skillhub.showAllAgents"
    private let fm = FileManager.default

    init() {
        self.languageChoice = LanguageChoice(rawValue: UserDefaults.standard.string(forKey: Self.languageKey) ?? "") ?? .system
        self.theme = ThemeChoice.stored
        self.showAllAgents = UserDefaults.standard.bool(forKey: Self.showAllAgentsKey)
        if UserDefaults.standard.object(forKey: Self.autoUpdateKey) == nil {
            self.autoCheckUpdates = true
        } else {
            self.autoCheckUpdates = UserDefaults.standard.bool(forKey: Self.autoUpdateKey)
        }
        if let customPath = UserDefaults.standard.string(forKey: Self.canonicalPathKey), !customPath.isEmpty {
            self.canonicalURL = URL(fileURLWithPath: (customPath as NSString).expandingTildeInPath, isDirectory: true)
        }

        loadTargets()
        ensureCanonicalDirectory()
        refresh()

        if autoCheckUpdates {
            UpdateCenter.shared.check(reportFailure: false)
        }
    }

    var chinese: Bool {
        switch languageChoice {
        case .zh: return true
        case .en: return false
        case .system: return Locale.preferredLanguages.first?.hasPrefix("zh") == true
        }
    }

    func s(_ zh: String, _ en: String) -> String {
        chinese ? zh : en
    }

    var hasCustomCanonicalPath: Bool {
        canonicalURL.standardizedFileURL.path != Self.defaultCanonicalURL.standardizedFileURL.path
    }

    var canonicalShortPath: String {
        let home = fm.homeDirectoryForCurrentUser.path
        let p = canonicalURL.path
        if p.hasPrefix(home) {
            return "~" + p.dropFirst(home.count)
        }
        return p
    }

    func setCanonicalDirectory(_ url: URL) {
        canonicalURL = url
        UserDefaults.standard.set(url.path, forKey: Self.canonicalPathKey)
        ensureCanonicalDirectory()
        refresh()
        showStatus(s("统一库目录已更新", "Skill library folder updated"))
    }

    func resetCanonicalDirectory() {
        canonicalURL = Self.defaultCanonicalURL
        UserDefaults.standard.removeObject(forKey: Self.canonicalPathKey)
        ensureCanonicalDirectory()
        refresh()
        showStatus(s("已恢复默认统一库目录", "Restored default library folder"))
    }

    func targetDisplayName(_ target: SkillTarget) -> String {
        if target.isBuiltIn {
            if let spec = AgentDetector.specs.first(where: { $0.id == target.id }) {
                return chinese ? "\(spec.zhName)（全局）" : "\(spec.enName) (Global)"
            }
        }
        return target.name
    }

    func targetShortAgentName(_ target: SkillTarget) -> String {
        if target.isBuiltIn, let spec = AgentDetector.specs.first(where: { $0.id == target.id }) {
            return chinese ? spec.zhName : spec.enName
        }
        return target.name
    }

    var builtInAgentTargets: [SkillTarget] {
        targets.filter(\.isBuiltIn)
    }

    var customProjectTargets: [SkillTarget] {
        targets.filter { !$0.isBuiltIn }
    }

    var detectedAgentCount: Int {
        builtInAgentTargets.filter(\.isDetected).count
    }

    func visibleTargets(for skill: SkillItem? = nil) -> [SkillTarget] {
        targets.filter { target in
            if !target.isBuiltIn { return true }
            if showAllAgents || target.isDetected { return true }
            if let skill, let state = skill.targetStates[target.id], state != .missing {
                return true
            }
            return false
        }
    }

    var sidebarTargets: [SkillTarget] {
        showAllAgents ? targets : targets.filter { !$0.isBuiltIn || $0.isDetected }
    }

    var filteredSkills: [SkillItem] {
        let q = searchText.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        guard !q.isEmpty else { return skills }
        return skills.filter {
            $0.name.lowercased().contains(q)
                || $0.description.lowercased().contains(q)
                || $0.sourceTargetName.lowercased().contains(q)
        }
    }

    var canonicalSkills: [SkillItem] {
        filteredSkills.filter(\.isCanonical)
    }

    var pendingMigrationSkills: [SkillItem] {
        filteredSkills.filter { !$0.isCanonical }
    }

    var selectedSkill: SkillItem? {
        guard let id = selectedSkillID else { return skills.first }
        return skills.first { $0.id == id }
    }

    // MARK: - Targets & Detection

    func loadTargets() {
        let detectedBuiltIns = AgentDetector.detectAll()
        var customList: [SkillTarget] = []
        if let data = UserDefaults.standard.data(forKey: Self.customTargetsKey),
           let saved = try? JSONDecoder().decode([SkillTarget].self, from: data) {
            customList = saved.compactMap { item in
                if detectedBuiltIns.contains(where: { $0.path == item.path }) {
                    return nil
                }
                var updated = item
                if updated.brand == nil {
                    updated.brand = AgentDetector.inferBrand(forProjectPath: updated.path)
                }
                updated.isDetected = fm.fileExists(atPath: updated.expandedURL.path)
                return updated
            }
        }
        targets = detectedBuiltIns + customList
    }

    private func saveCustomTargets() {
        let custom = targets.filter { !$0.isBuiltIn }
        if let data = try? JSONEncoder().encode(custom) {
            UserDefaults.standard.set(data, forKey: Self.customTargetsKey)
        }
    }

    func addCustomTarget(name: String, path: String) {
        let expanded = (path as NSString).expandingTildeInPath.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !expanded.isEmpty else { return }
        if targets.contains(where: { $0.expandedURL.standardizedFileURL.path == URL(fileURLWithPath: expanded).standardizedFileURL.path }) {
            showError(s("该目录已在目标列表中。", "This folder is already in your target list."))
            return
        }
        let cleanName = name.trimmingCharacters(in: .whitespacesAndNewlines)
        let finalName = cleanName.isEmpty ? URL(fileURLWithPath: expanded).lastPathComponent : cleanName
        let inferredBrand = AgentDetector.inferBrand(forProjectPath: expanded)
        let target = SkillTarget(
            id: "custom-\(UUID().uuidString.prefix(8))",
            name: finalName,
            path: expanded,
            isBuiltIn: false,
            icon: "folder.badge.gearshape",
            brand: inferredBrand,
            isDetected: true,
            detectionNote: ""
        )
        targets.append(target)
        saveCustomTargets()
        refresh()
        showStatus(s("已添加目标目录：\(finalName)", "Added target folder: \(finalName)"))
    }

    func removeCustomTarget(_ target: SkillTarget) {
        guard !target.isBuiltIn else { return }
        targets.removeAll { $0.id == target.id }
        saveCustomTargets()
        refresh()
        showStatus(s("已移除目标目录：\(target.name)（未删除磁盘文件）", "Removed target: \(target.name) (files kept on disk)"))
    }

    func rescanAgentsAndSkills() {
        loadTargets()
        refresh()
        showStatus(s(
            "已检测 \(detectedAgentCount)/\(builtInAgentTargets.count) 个 AI Agent",
            "Detected \(detectedAgentCount)/\(builtInAgentTargets.count) AI agents"
        ))
    }

    // MARK: - Scanning

    func ensureCanonicalDirectory() {
        if !fm.fileExists(atPath: canonicalURL.path) {
            try? fm.createDirectory(at: canonicalURL, withIntermediateDirectories: true)
        }
    }

    func refresh() {
        ensureCanonicalDirectory()
        // Refresh agent detection each scan (<2ms)
        let detectedBuiltIns = AgentDetector.detectAll()
        let custom = targets.filter { !$0.isBuiltIn }.map { item -> SkillTarget in
            var copy = item
            if copy.brand == nil {
                copy.brand = AgentDetector.inferBrand(forProjectPath: copy.path)
            }
            copy.isDetected = fm.fileExists(atPath: copy.expandedURL.path)
            return copy
        }
        targets = detectedBuiltIns + custom

        var items: [SkillItem] = []
        var canonicalNames: Set<String> = []

        // 1. Canonical skills
        for folder in listSubdirectories(in: canonicalURL) {
            let name = folder.lastPathComponent
            if name.contains(".bak-") { continue }
            let skillFile = folder.appendingPathComponent("SKILL.md")
            guard fm.fileExists(atPath: skillFile.path) else { continue }
            let item = buildSkillItem(
                id: "canonical:\(name)",
                folder: folder,
                name: name,
                isCanonical: true,
                sourceTargetName: s("统一库", "Library"),
                sourceBrand: nil
            )
            items.append(item)
            canonicalNames.insert(name)
        }

        // 2. Real (non-symlink) skills sitting directly in target directories
        var seenStandalonePaths: Set<String> = []
        for target in targets {
            let url = target.expandedURL
            guard fm.fileExists(atPath: url.path) else { continue }
            for folder in listSubdirectories(in: url) {
                let name = folder.lastPathComponent
                if name.contains(".bak-") { continue }
                if isSymlink(at: folder) { continue }
                let stdPath = folder.standardizedFileURL.path
                if seenStandalonePaths.contains(stdPath) { continue }
                let skillFile = folder.appendingPathComponent("SKILL.md")
                guard fm.fileExists(atPath: skillFile.path) else { continue }
                // If already collected in canonical store, targetStates on canonical item shows .independent conflict
                if canonicalNames.contains(name) { continue }
                seenStandalonePaths.insert(stdPath)

                let item = buildSkillItem(
                    id: "standalone:\(target.id):\(name)",
                    folder: folder,
                    name: name,
                    isCanonical: false,
                    sourceTargetName: targetShortAgentName(target),
                    sourceBrand: target.brand
                )
                items.append(item)
            }
        }

        // 3. Populate targetStates for every skill
        for idx in items.indices {
            var item = items[idx]
            var states: [String: LinkState] = [:]
            let expectedCanonicalPath = canonicalURL.appendingPathComponent(item.name).standardizedFileURL.path
            for target in targets {
                let entryURL = target.expandedURL.appendingPathComponent(item.name)
                states[target.id] = linkState(at: entryURL, expectedCanonicalPath: expectedCanonicalPath)
            }
            item.targetStates = states
            items[idx] = item
        }

        items.sort { lhs, rhs in
            if lhs.isCanonical != rhs.isCanonical {
                return lhs.isCanonical && !rhs.isCanonical
            }
            return lhs.name.localizedCaseInsensitiveCompare(rhs.name) == .orderedAscending
        }

        skills = items
        if let sel = selectedSkillID, skills.contains(where: { $0.id == sel }) {
            // keep current selection
        } else {
            selectedSkillID = skills.first?.id
        }
    }

    private func buildSkillItem(
        id: String,
        folder: URL,
        name: String,
        isCanonical: Bool,
        sourceTargetName: String,
        sourceBrand: AgentBrandKind?
    ) -> SkillItem {
        let skillFile = folder.appendingPathComponent("SKILL.md")
        let content = (try? String(contentsOf: skillFile, encoding: .utf8)) ?? ""
        let parsed = FrontmatterParser.parse(content: content, fallbackName: name)
        let attrs = try? fm.attributesOfItem(atPath: skillFile.path)
        let modified = attrs?[.modificationDate] as? Date

        let children = (try? fm.contentsOfDirectory(at: folder, includingPropertiesForKeys: nil, options: [.skipsHiddenFiles])) ?? []
        let extras = children
            .map(\.lastPathComponent)
            .filter { $0 != "SKILL.md" }
            .sorted()

        return SkillItem(
            id: id,
            name: name,
            description: parsed.description,
            folderURL: folder,
            skillFileURL: skillFile,
            isCanonical: isCanonical,
            sourceTargetName: sourceTargetName,
            sourceBrand: sourceBrand,
            extraFiles: extras,
            lastModified: modified,
            targetStates: [:]
        )
    }

    private func listSubdirectories(in dir: URL) -> [URL] {
        guard let items = try? fm.contentsOfDirectory(
            at: dir,
            includingPropertiesForKeys: [.isDirectoryKey, .isSymbolicLinkKey],
            options: [.skipsHiddenFiles]
        ) else {
            return []
        }
        return items.filter { url in
            var isDir: ObjCBool = false
            return fm.fileExists(atPath: url.path, isDirectory: &isDir) && isDir.boolValue
        }
    }

    private func isSymlink(at url: URL) -> Bool {
        guard let attrs = try? fm.attributesOfItem(atPath: url.path),
              let type = attrs[.type] as? FileAttributeType else {
            return false
        }
        return type == .typeSymbolicLink
    }

    private func linkState(at entryURL: URL, expectedCanonicalPath: String) -> LinkState {
        var isDir: ObjCBool = false
        let exists = fm.fileExists(atPath: entryURL.path, isDirectory: &isDir)
        if isSymlink(at: entryURL) {
            if let dest = try? fm.destinationOfSymbolicLink(atPath: entryURL.path) {
                let resolvedDest: String
                if dest.hasPrefix("/") {
                    resolvedDest = URL(fileURLWithPath: dest).standardizedFileURL.path
                } else {
                    resolvedDest = entryURL.deletingLastPathComponent().appendingPathComponent(dest).standardizedFileURL.path
                }
                if resolvedDest == expectedCanonicalPath {
                    return .linked
                }
                return .linkedOther(dest)
            }
            return .linkedOther("unknown")
        }
        if exists {
            return .independent
        }
        return .missing
    }

    func skillCount(in target: SkillTarget) -> Int {
        let url = target.expandedURL
        guard fm.fileExists(atPath: url.path) else { return 0 }
        return listSubdirectories(in: url).filter { folder in
            !folder.lastPathComponent.contains(".bak-")
                && fm.fileExists(atPath: folder.appendingPathComponent("SKILL.md").path)
        }.count
    }

    // MARK: - Actions

    func readSkillContent(_ skill: SkillItem) -> String {
        readTextFile(skill.skillFileURL)
    }

    func readTextFile(_ url: URL) -> String {
        (try? String(contentsOf: url, encoding: .utf8)) ?? ""
    }

    func saveTextFile(_ url: URL, content: String) {
        do {
            try content.write(to: url, atomically: true, encoding: .utf8)
            refresh()
            showStatus(s("已保存 \(url.lastPathComponent)", "Saved \(url.lastPathComponent)"))
        } catch {
            showError(s("保存失败：\(error.localizedDescription)", "Save failed: \(error.localizedDescription)"))
        }
    }

    func saveSkillContent(_ skill: SkillItem, content: String) {
        saveTextFile(skill.skillFileURL, content: content)
    }

    func toggleLink(skill: SkillItem, target: SkillTarget) {
        let tName = targetDisplayName(target)
        guard skill.isCanonical else {
            showError(s(
                "请先将「\(skill.name)」归集到统一库，再启用跨端软链接。",
                "Collect \"\(skill.name)\" into the library first before linking."
            ))
            return
        }
        let targetDir = target.expandedURL
        let entryURL = targetDir.appendingPathComponent(skill.name)
        let sourceURL = canonicalURL.appendingPathComponent(skill.name)
        let state = skill.targetStates[target.id] ?? .missing

        do {
            switch state {
            case .linked:
                try fm.removeItem(at: entryURL)
                showStatus(s("已在 \(tName) 中停用 \(skill.name)", "Unlinked \(skill.name) from \(tName)"))
            case .missing:
                if !fm.fileExists(atPath: targetDir.path) {
                    try fm.createDirectory(at: targetDir, withIntermediateDirectories: true)
                }
                try fm.createSymbolicLink(at: entryURL, withDestinationURL: sourceURL)
                showStatus(s("已将 \(skill.name) 链接到 \(tName)", "Linked \(skill.name) to \(tName)"))
            case .linkedOther:
                try fm.removeItem(at: entryURL)
                try fm.createSymbolicLink(at: entryURL, withDestinationURL: sourceURL)
                showStatus(s("已将 \(tName) 中的 \(skill.name) 重定向到统一库", "Pointed \(skill.name) in \(tName) to library"))
            case .independent:
                showError(s(
                    "\(tName) 中已存在同名独立目录，请先备份或删除后再链接。",
                    "An independent folder with this name already exists in \(tName)."
                ))
            }
            refresh()
        } catch {
            showError(s("操作失败：\(error.localizedDescription)", "Failed: \(error.localizedDescription)"))
        }
    }

    func migrateToCanonical(_ skill: SkillItem) {
        guard !skill.isCanonical else { return }
        let dest = canonicalURL.appendingPathComponent(skill.name)
        if fm.fileExists(atPath: dest.path) {
            showError(s(
                "统一库中已存在同名 skill「\(skill.name)」，请先处理冲突。",
                "\"\(skill.name)\" already exists in the library."
            ))
            return
        }
        let originalURL = skill.folderURL
        do {
            ensureCanonicalDirectory()
            try fm.moveItem(at: originalURL, to: dest)
            try fm.createSymbolicLink(at: originalURL, withDestinationURL: dest)
            selectedSkillID = "canonical:\(skill.name)"
            refresh()
            showStatus(s(
                "已将「\(skill.name)」归集到统一库，并在原位置保留软链接",
                "Collected \"\(skill.name)\" into library and linked original location"
            ))
        } catch {
            showError(s("归集失败：\(error.localizedDescription)", "Migration failed: \(error.localizedDescription)"))
        }
    }

    func createSkill(rawName: String, description: String, initialTargetIDs: Set<String>) {
        let slug = rawName
            .trimmingCharacters(in: .whitespacesAndNewlines)
            .lowercased()
            .replacingOccurrences(of: " ", with: "-")
            .filter { $0.isLetter || $0.isNumber || $0 == "-" || $0 == "_" }

        guard !slug.isEmpty else {
            showError(s(
                "请输入有效的 Skill 名称（字母、数字、连字符或下划线）。",
                "Enter a valid skill name (letters, numbers, hyphens, or underscores)."
            ))
            return
        }

        let folder = canonicalURL.appendingPathComponent(slug, isDirectory: true)
        if fm.fileExists(atPath: folder.path) {
            showError(s("已存在名为「\(slug)」的 Skill。", "Skill \"\(slug)\" already exists."))
            return
        }

        let desc = description.trimmingCharacters(in: .whitespacesAndNewlines)
        let finalDesc = desc.isEmpty ? "Describe when and how the agent should use this skill." : desc
        let template = """
        ---
        name: \(slug)
        description: >-
          \(finalDesc)
        ---

        # \(slug)

        ## When to Use

        - 

        ## Instructions

        1. 
        """

        do {
            ensureCanonicalDirectory()
            try fm.createDirectory(at: folder, withIntermediateDirectories: true)
            let skillFile = folder.appendingPathComponent("SKILL.md")
            try template.write(to: skillFile, atomically: true, encoding: .utf8)

            for target in targets where initialTargetIDs.contains(target.id) {
                let targetDir = target.expandedURL
                if !fm.fileExists(atPath: targetDir.path) {
                    try fm.createDirectory(at: targetDir, withIntermediateDirectories: true)
                }
                let entryURL = targetDir.appendingPathComponent(slug)
                if !fm.fileExists(atPath: entryURL.path) && !isSymlink(at: entryURL) {
                    try fm.createSymbolicLink(at: entryURL, withDestinationURL: folder)
                }
            }

            refresh()
            selectedSkillID = "canonical:\(slug)"
            showStatus(s("已创建 Skill「\(slug)」", "Created skill \"\(slug)\""))
        } catch {
            showError(s("创建失败：\(error.localizedDescription)", "Creation failed: \(error.localizedDescription)"))
        }
    }

    func deleteSkill(_ skill: SkillItem) {
        do {
            if skill.isCanonical {
                for target in targets {
                    let entryURL = target.expandedURL.appendingPathComponent(skill.name)
                    if case .linked = (skill.targetStates[target.id] ?? .missing) {
                        try? fm.removeItem(at: entryURL)
                    }
                }
            }
            try fm.trashItem(at: skill.folderURL, resultingItemURL: nil)
            if selectedSkillID == skill.id {
                selectedSkillID = nil
            }
            refresh()
            showStatus(s("已移至废纸篓并清理对应软链接", "Moved to Trash and cleaned up symlinks"))
        } catch {
            showError(s("删除失败：\(error.localizedDescription)", "Delete failed: \(error.localizedDescription)"))
        }
    }

    func revealInFinder(_ url: URL) {
        if fm.fileExists(atPath: url.path) {
            NSWorkspace.shared.activateFileViewerSelecting([url])
        } else {
            NSWorkspace.shared.selectFile(nil, inFileViewerRootedAtPath: url.deletingLastPathComponent().path)
        }
    }

    func openInDefaultEditor(_ url: URL) {
        NSWorkspace.shared.open(url)
    }

    private func showStatus(_ message: String) {
        errorMessage = nil
        statusMessage = message
        Task { @MainActor in
            try? await Task.sleep(nanoseconds: 3_500_000_000)
            if self.statusMessage == message {
                self.statusMessage = nil
            }
        }
    }

    private func showError(_ message: String) {
        statusMessage = nil
        errorMessage = message
    }
}
