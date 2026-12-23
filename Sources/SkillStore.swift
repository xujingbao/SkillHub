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
    @Published var multiSelectedSkillIDs: Set<String> = []
    @Published var searchText: String = ""
    @Published var activeFilter: SkillFilter = .all
    @Published var statusMessage: String?
    @Published var errorMessage: String?
    @Published var isShowingNewSkillSheet: Bool = false
    @Published var isShowingAddTargetSheet: Bool = false
    @Published var isShowingImportSheet: Bool = false
    @Published var isShowingConflictSheet: Bool = false
    @Published var isImporting: Bool = false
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
    private var watcher: DirectoryWatcher?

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

        self.watcher = DirectoryWatcher { [weak self] in
            self?.refreshFromWatcher()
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
        return skills.filter { skill in
            let matchesFilter: Bool
            switch activeFilter {
            case .all:
                matchesFilter = true
            case .linked:
                matchesFilter = skill.isCanonical && skill.activeLinkCount > 0
            case .unlinked:
                matchesFilter = skill.isCanonical && skill.activeLinkCount == 0
            case .uncollected:
                matchesFilter = !skill.isCanonical
            case .conflicts:
                matchesFilter = skill.hasConflict
            }
            guard matchesFilter else { return false }
            guard !q.isEmpty else { return true }
            return skill.name.lowercased().contains(q)
                || skill.description.lowercased().contains(q)
                || skill.sourceTargetName.lowercased().contains(q)
                || skill.rawContent.lowercased().contains(q)
        }
    }

    var canonicalSkills: [SkillItem] {
        filteredSkills.filter(\.isCanonical)
    }

    var pendingMigrationSkills: [SkillItem] {
        filteredSkills.filter { !$0.isCanonical }
    }

    var allConflicts: [SkillConflict] {
        var result: [SkillConflict] = []
        for skill in skills where skill.isCanonical {
            for target in targets {
                let state = skill.targetStates[target.id] ?? .missing
                let entryURL = target.expandedURL.appendingPathComponent(skill.name)
                switch state {
                case .independent:
                    result.append(SkillConflict(
                        skillName: skill.name,
                        canonicalFolderURL: skill.folderURL,
                        target: target,
                        targetEntryURL: entryURL,
                        kind: .independentCopy
                    ))
                case .broken(let dest):
                    result.append(SkillConflict(
                        skillName: skill.name,
                        canonicalFolderURL: skill.folderURL,
                        target: target,
                        targetEntryURL: entryURL,
                        kind: .brokenLink(dest)
                    ))
                case .linkedOther(let dest):
                    result.append(SkillConflict(
                        skillName: skill.name,
                        canonicalFolderURL: skill.folderURL,
                        target: target,
                        targetEntryURL: entryURL,
                        kind: .externalLink(dest)
                    ))
                case .linked, .missing:
                    break
                }
            }
        }
        return result
    }

    var multiSelectedSkills: [SkillItem] {
        skills.filter { multiSelectedSkillIDs.contains($0.id) }
    }

    var selectedSkill: SkillItem? {
        if let id = selectedSkillID, let match = skills.first(where: { $0.id == id }) {
            return match
        }
        if multiSelectedSkillIDs.count == 1, let onlyID = multiSelectedSkillIDs.first,
           let match = skills.first(where: { $0.id == onlyID }) {
            return match
        }
        return skills.first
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
        let validIDs = Set(items.map(\.id))
        multiSelectedSkillIDs = multiSelectedSkillIDs.intersection(validIDs)
        if let sel = selectedSkillID, validIDs.contains(sel) {
            // keep current selection
        } else {
            selectedSkillID = skills.first?.id
        }
        updateWatcher()
    }

    private func updateWatcher() {
        var urlsToWatch = [canonicalURL]
        urlsToWatch.append(contentsOf: targets.map(\.expandedURL))
        watcher?.watch(urls: urlsToWatch)
    }

    func refreshFromWatcher() {
        refresh()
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
            targetStates: [:],
            rawContent: content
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
                if !fm.fileExists(atPath: resolvedDest) {
                    return .broken(dest)
                }
                if resolvedDest == expectedCanonicalPath {
                    return .linked
                }
                return .linkedOther(dest)
            }
            return .broken("unknown")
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
            watcher?.suppressEvents()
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
            watcher?.suppressEvents()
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
            case .linkedOther, .broken:
                try fm.removeItem(at: entryURL)
                try fm.createSymbolicLink(at: entryURL, withDestinationURL: sourceURL)
                showStatus(s("已将 \(tName) 中的 \(skill.name) 重定向到统一库", "Pointed \(skill.name) in \(tName) to library"))
            case .independent:
                isShowingConflictSheet = true
                showError(s(
                    "\(tName) 中已存在同名独立目录，可在冲突解决弹窗中处理。",
                    "An independent folder with this name already exists in \(tName). Resolve it in Conflicts."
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
            isShowingConflictSheet = true
            showError(s(
                "统一库中已存在同名 skill「\(skill.name)」，请在冲突处理中解决。",
                "\"\(skill.name)\" already exists in the library. Resolve in Conflicts."
            ))
            return
        }
        let originalURL = skill.folderURL
        do {
            watcher?.suppressEvents()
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

    func collectAllPendingSkills() {
        let pending = skills.filter { !$0.isCanonical }
        guard !pending.isEmpty else { return }
        watcher?.suppressEvents()
        ensureCanonicalDirectory()

        var collectedCount = 0
        var skippedCount = 0

        for skill in pending {
            let dest = canonicalURL.appendingPathComponent(skill.name)
            if fm.fileExists(atPath: dest.path) {
                skippedCount += 1
                continue
            }
            do {
                try fm.moveItem(at: skill.folderURL, to: dest)
                try fm.createSymbolicLink(at: skill.folderURL, withDestinationURL: dest)
                collectedCount += 1
            } catch {
                skippedCount += 1
            }
        }
        refresh()
        if skippedCount > 0 {
            showStatus(s(
                "已归集 \(collectedCount) 个 Skill，跳过 \(skippedCount) 个同名冲突",
                "Collected \(collectedCount) skills, skipped \(skippedCount) conflicts"
            ))
        } else {
            showStatus(s("已全部归集 \(collectedCount) 个 Skill 到统一库", "Collected all \(collectedCount) skills into library"))
        }
    }

    func repairAllBrokenLinks() {
        watcher?.suppressEvents()
        var repaired = 0
        for conflict in allConflicts {
            if case .brokenLink = conflict.kind {
                do {
                    try fm.removeItem(at: conflict.targetEntryURL)
                    try fm.createSymbolicLink(at: conflict.targetEntryURL, withDestinationURL: conflict.canonicalFolderURL)
                    repaired += 1
                } catch {
                    // continue
                }
            }
        }
        refresh()
        showStatus(s("已修复 \(repaired) 个失效软链接", "Repaired \(repaired) broken symlinks"))
    }

    func batchToggleLink(skillIDs: Set<String>, target: SkillTarget, enable: Bool) {
        let selected = skills.filter { skillIDs.contains($0.id) && $0.isCanonical }
        guard !selected.isEmpty else { return }
        watcher?.suppressEvents()
        let targetDir = target.expandedURL
        var updated = 0

        for skill in selected {
            let entryURL = targetDir.appendingPathComponent(skill.name)
            let sourceURL = canonicalURL.appendingPathComponent(skill.name)
            let state = skill.targetStates[target.id] ?? .missing
            do {
                if enable {
                    switch state {
                    case .missing:
                        if !fm.fileExists(atPath: targetDir.path) {
                            try fm.createDirectory(at: targetDir, withIntermediateDirectories: true)
                        }
                        try fm.createSymbolicLink(at: entryURL, withDestinationURL: sourceURL)
                        updated += 1
                    case .broken, .linkedOther:
                        try fm.removeItem(at: entryURL)
                        try fm.createSymbolicLink(at: entryURL, withDestinationURL: sourceURL)
                        updated += 1
                    case .linked, .independent:
                        break
                    }
                } else {
                    if case .linked = state {
                        try fm.removeItem(at: entryURL)
                        updated += 1
                    }
                }
            } catch {
                // continue others
            }
        }

        refresh()
        let tName = targetShortAgentName(target)
        showStatus(enable
            ? s("已批量链接 \(updated) 个 Skill 到 \(tName)", "Linked \(updated) skills to \(tName)")
            : s("已从 \(tName) 批量停用 \(updated) 个 Skill", "Unlinked \(updated) skills from \(tName)"))
    }

    func batchDeleteSkills(skillIDs: Set<String>) {
        let selected = skills.filter { skillIDs.contains($0.id) }
        guard !selected.isEmpty else { return }
        watcher?.suppressEvents()
        var removed = 0
        for skill in selected {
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
                removed += 1
            } catch {
                // continue
            }
        }
        multiSelectedSkillIDs.removeAll()
        refresh()
        showStatus(s("已将 \(removed) 个 Skill 移至废纸篓", "Moved \(removed) skills to Trash"))
    }

    func resolveConflictUseCanonical(_ conflict: SkillConflict) {
        do {
            watcher?.suppressEvents()
            if isSymlink(at: conflict.targetEntryURL) {
                try fm.removeItem(at: conflict.targetEntryURL)
            } else if fm.fileExists(atPath: conflict.targetEntryURL.path) {
                try fm.trashItem(at: conflict.targetEntryURL, resultingItemURL: nil)
            }
            try fm.createSymbolicLink(at: conflict.targetEntryURL, withDestinationURL: conflict.canonicalFolderURL)
            refresh()
            showStatus(s("已保留统一库版本并重建软链接", "Kept library version and relinked"))
        } catch {
            showError(s("冲突处理失败：\(error.localizedDescription)", "Conflict resolution failed: \(error.localizedDescription)"))
        }
    }

    func resolveConflictOverwriteCanonical(_ conflict: SkillConflict) {
        do {
            watcher?.suppressEvents()
            if fm.fileExists(atPath: conflict.canonicalFolderURL.path) {
                try fm.trashItem(at: conflict.canonicalFolderURL, resultingItemURL: nil)
            }
            try fm.moveItem(at: conflict.targetEntryURL, to: conflict.canonicalFolderURL)
            try fm.createSymbolicLink(at: conflict.targetEntryURL, withDestinationURL: conflict.canonicalFolderURL)
            refresh()
            showStatus(s("已使用 \(targetShortAgentName(conflict.target)) 版本覆盖统一库", "Replaced library with \(targetShortAgentName(conflict.target)) copy"))
        } catch {
            showError(s("冲突处理失败：\(error.localizedDescription)", "Conflict resolution failed: \(error.localizedDescription)"))
        }
    }

    func resolveConflictRenameIndependent(_ conflict: SkillConflict, newName: String) {
        let slug = sanitizeSlug(newName)
        guard !slug.isEmpty else {
            showError(s("请输入有效的名称。", "Enter a valid name."))
            return
        }
        let renamedURL = conflict.target.expandedURL.appendingPathComponent(slug, isDirectory: true)
        guard !fm.fileExists(atPath: renamedURL.path) else {
            showError(s("目标目录中已存在「\(slug)」。", "\"\(slug)\" already exists in target folder."))
            return
        }
        do {
            watcher?.suppressEvents()
            try fm.moveItem(at: conflict.targetEntryURL, to: renamedURL)
            refresh()
            showStatus(s("已重命名为「\(slug)」", "Renamed to \"\(slug)\""))
        } catch {
            showError(s("重命名失败：\(error.localizedDescription)", "Rename failed: \(error.localizedDescription)"))
        }
    }

    func sanitizeSlug(_ raw: String) -> String {
        raw
            .trimmingCharacters(in: .whitespacesAndNewlines)
            .lowercased()
            .replacingOccurrences(of: " ", with: "-")
            .filter { $0.isLetter || $0.isNumber || $0 == "-" || $0 == "_" }
    }

    func createSkill(
        rawName: String,
        description: String,
        initialTargetIDs: Set<String>,
        template: SkillTemplate = .basic
    ) {
        let slug = sanitizeSlug(rawName)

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
        let content = """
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
            watcher?.suppressEvents()
            ensureCanonicalDirectory()
            try fm.createDirectory(at: folder, withIntermediateDirectories: true)
            let skillFile = folder.appendingPathComponent("SKILL.md")
            try content.write(to: skillFile, atomically: true, encoding: .utf8)

            if template == .withScripts || template == .full {
                let scriptsDir = folder.appendingPathComponent("scripts", isDirectory: true)
                try fm.createDirectory(at: scriptsDir, withIntermediateDirectories: true)
                let helper = """
                #!/usr/bin/env bash
                set -euo pipefail

                echo "Running \(slug) helper..."
                """
                let scriptURL = scriptsDir.appendingPathComponent("run.sh")
                try helper.write(to: scriptURL, atomically: true, encoding: .utf8)
                try? fm.setAttributes([.posixPermissions: 0o755], ofItemAtPath: scriptURL.path)
            }

            if template == .full {
                let refsDir = folder.appendingPathComponent("references", isDirectory: true)
                try fm.createDirectory(at: refsDir, withIntermediateDirectories: true)
                try "# References\n\nAdd reference notes or specs here.\n".write(
                    to: refsDir.appendingPathComponent("README.md"),
                    atomically: true,
                    encoding: .utf8
                )
                let templatesDir = folder.appendingPathComponent("templates", isDirectory: true)
                try fm.createDirectory(at: templatesDir, withIntermediateDirectories: true)
            }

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
            watcher?.suppressEvents()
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

    // MARK: - File Tree Operations

    func createFileInSkill(parentDir: URL, name: String, isDirectory: Bool) -> URL? {
        let cleanName = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !cleanName.isEmpty, !cleanName.contains("/"), cleanName != ".", cleanName != ".." else {
            showError(s("请输入有效的文件或目录名。", "Enter a valid file or folder name."))
            return nil
        }
        let targetURL = parentDir.appendingPathComponent(cleanName, isDirectory: isDirectory)
        guard !fm.fileExists(atPath: targetURL.path) else {
            showError(s("「\(cleanName)」已存在。", "\"\(cleanName)\" already exists."))
            return nil
        }
        do {
            watcher?.suppressEvents()
            if isDirectory {
                try fm.createDirectory(at: targetURL, withIntermediateDirectories: true)
            } else {
                try "".write(to: targetURL, atomically: true, encoding: .utf8)
            }
            refresh()
            showStatus(s("已创建 \(cleanName)", "Created \(cleanName)"))
            return targetURL
        } catch {
            showError(s("创建失败：\(error.localizedDescription)", "Create failed: \(error.localizedDescription)"))
            return nil
        }
    }

    func renameFileInSkill(url: URL, newName: String) -> URL? {
        let cleanName = newName.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !cleanName.isEmpty, !cleanName.contains("/") else {
            showError(s("请输入有效的名称。", "Enter a valid name."))
            return nil
        }
        guard url.lastPathComponent != "SKILL.md" else {
            showError(s("不能重命名 SKILL.md。", "Cannot rename SKILL.md."))
            return nil
        }
        let destURL = url.deletingLastPathComponent().appendingPathComponent(cleanName)
        guard !fm.fileExists(atPath: destURL.path) else {
            showError(s("「\(cleanName)」已存在。", "\"\(cleanName)\" already exists."))
            return nil
        }
        do {
            watcher?.suppressEvents()
            try fm.moveItem(at: url, to: destURL)
            refresh()
            showStatus(s("已重命名为 \(cleanName)", "Renamed to \(cleanName)"))
            return destURL
        } catch {
            showError(s("重命名失败：\(error.localizedDescription)", "Rename failed: \(error.localizedDescription)"))
            return nil
        }
    }

    func deleteFileInSkill(url: URL) {
        guard url.lastPathComponent != "SKILL.md" else {
            showError(s("不能删除 SKILL.md。", "Cannot delete SKILL.md."))
            return
        }
        do {
            watcher?.suppressEvents()
            try fm.trashItem(at: url, resultingItemURL: nil)
            refresh()
            showStatus(s("已将 \(url.lastPathComponent) 移至废纸篓", "Moved \(url.lastPathComponent) to Trash"))
        } catch {
            showError(s("删除失败：\(error.localizedDescription)", "Delete failed: \(error.localizedDescription)"))
        }
    }

    // MARK: - Import & Export

    func importFromLocalFolder(_ url: URL, initialTargetIDs: Set<String>) {
        watcher?.suppressEvents()
        ensureCanonicalDirectory()

        let skillDirs = findSkillDirectories(in: url)
        guard !skillDirs.isEmpty else {
            showError(s("所选目录中未找到包含 SKILL.md 的 Skill。", "No skill folder containing SKILL.md found."))
            return
        }

        var imported: [String] = []
        var skipped: [String] = []

        for srcDir in skillDirs {
            let slug = sanitizeSlug(srcDir.lastPathComponent)
            guard !slug.isEmpty else { continue }
            let destDir = canonicalURL.appendingPathComponent(slug, isDirectory: true)
            if fm.fileExists(atPath: destDir.path) {
                skipped.append(slug)
                continue
            }
            do {
                try fm.copyItem(at: srcDir, to: destDir)
                linkSkill(slug: slug, canonicalFolder: destDir, targetIDs: initialTargetIDs)
                imported.append(slug)
            } catch {
                skipped.append(slug)
            }
        }

        refresh()
        if let first = imported.first {
            selectedSkillID = "canonical:\(first)"
        }
        if imported.isEmpty {
            showError(s("未能导入（已存在同名 Skill：\(skipped.joined(separator: ", "))）", "Nothing imported (already exists: \(skipped.joined(separator: ", ")))"))
        } else if skipped.isEmpty {
            showStatus(s("已成功导入 \(imported.count) 个 Skill", "Imported \(imported.count) skill(s)"))
        } else {
            showStatus(s("已导入 \(imported.count) 个，跳过同名 \(skipped.count) 个", "Imported \(imported.count), skipped \(skipped.count) existing"))
        }
    }

    func importFromZip(_ zipURL: URL, initialTargetIDs: Set<String>) {
        isImporting = true
        let tempDir = fm.temporaryDirectory.appendingPathComponent("skillhub-zip-\(UUID().uuidString)", isDirectory: true)
        Task {
            defer {
                try? FileManager.default.removeItem(at: tempDir)
                self.isImporting = false
            }
            do {
                try FileManager.default.createDirectory(at: tempDir, withIntermediateDirectories: true)
                let output = try await Self.runCommand("/usr/bin/ditto", arguments: ["-x", "-k", zipURL.path, tempDir.path])
                if output.status != 0 {
                    showError(s("解压失败：\(output.stderr)", "Unzip failed: \(output.stderr)"))
                    return
                }
                importFromLocalFolder(tempDir, initialTargetIDs: initialTargetIDs)
            } catch {
                showError(s("导入 ZIP 失败：\(error.localizedDescription)", "ZIP import failed: \(error.localizedDescription)"))
            }
        }
    }

    func importFromGitHub(urlString: String, initialTargetIDs: Set<String>) {
        guard let spec = Self.parseGitHubURL(urlString) else {
            showError(s(
                "无效的 GitHub 地址，支持 https://github.com/owner/repo 或 owner/repo。",
                "Invalid GitHub URL. Use https://github.com/owner/repo or owner/repo."
            ))
            return
        }

        isImporting = true
        let tempDir = fm.temporaryDirectory.appendingPathComponent("skillhub-gh-\(UUID().uuidString)", isDirectory: true)
        Task {
            defer {
                try? FileManager.default.removeItem(at: tempDir)
                self.isImporting = false
            }
            do {
                var args = ["clone", "--depth", "1"]
                if let branch = spec.branch {
                    args.append(contentsOf: ["--branch", branch])
                }
                args.append(contentsOf: [spec.cloneURL, tempDir.path])

                let res = try await Self.runCommand("/usr/bin/git", arguments: args)
                if res.status != 0 {
                    showError(s("GitHub 克隆失败：\(res.stderr)", "GitHub clone failed: \(res.stderr)"))
                    return
                }

                let scanRoot: URL
                if let subpath = spec.subpath, !subpath.isEmpty {
                    scanRoot = tempDir.appendingPathComponent(subpath, isDirectory: true)
                } else {
                    scanRoot = tempDir
                }
                guard FileManager.default.fileExists(atPath: scanRoot.path) else {
                    showError(s("仓库中未找到子路径：\(spec.subpath ?? "")", "Subpath not found in repo: \(spec.subpath ?? "")"))
                    return
                }
                importFromLocalFolder(scanRoot, initialTargetIDs: initialTargetIDs)
            } catch {
                showError(s("GitHub 导入失败：\(error.localizedDescription)", "GitHub import failed: \(error.localizedDescription)"))
            }
        }
    }

    func exportSkillToZip(_ skill: SkillItem) {
        let panel = NSSavePanel()
        panel.allowedContentTypes = [.zip]
        panel.nameFieldStringValue = "\(skill.name).zip"
        panel.prompt = s("导出 Skill", "Export Skill")
        guard panel.runModal() == .OK, let destURL = panel.url else { return }

        Task {
            do {
                let res = try await Self.runCommand(
                    "/usr/bin/ditto",
                    arguments: ["-c", "-k", "--norsrc", "--keepParent", skill.folderURL.path, destURL.path]
                )
                if res.status == 0 {
                    showStatus(s("已导出到 \(destURL.lastPathComponent)", "Exported to \(destURL.lastPathComponent)"))
                } else {
                    showError(s("导出失败：\(res.stderr)", "Export failed: \(res.stderr)"))
                }
            } catch {
                showError(s("导出失败：\(error.localizedDescription)", "Export failed: \(error.localizedDescription)"))
            }
        }
    }

    func copyInstallCommand(for skill: SkillItem) {
        let cmd = "mkdir -p ~/.agents_skills && cp -R \"\(skill.folderURL.path)\" ~/.agents_skills/\(skill.name)"
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(cmd, forType: .string)
        showStatus(s("已复制安装命令到剪贴板", "Copied install command to clipboard"))
    }

    private func linkSkill(slug: String, canonicalFolder: URL, targetIDs: Set<String>) {
        for target in targets where targetIDs.contains(target.id) {
            let targetDir = target.expandedURL
            if !fm.fileExists(atPath: targetDir.path) {
                try? fm.createDirectory(at: targetDir, withIntermediateDirectories: true)
            }
            let entryURL = targetDir.appendingPathComponent(slug)
            if !fm.fileExists(atPath: entryURL.path) && !isSymlink(at: entryURL) {
                try? fm.createSymbolicLink(at: entryURL, withDestinationURL: canonicalFolder)
            }
        }
    }

    private func findSkillDirectories(in root: URL) -> [URL] {
        let directSkill = root.appendingPathComponent("SKILL.md")
        if fm.fileExists(atPath: directSkill.path) {
            return [root]
        }
        var found: [URL] = []
        if let enumerator = fm.enumerator(
            at: root,
            includingPropertiesForKeys: [.isDirectoryKey],
            options: [.skipsHiddenFiles]
        ) {
            while let item = enumerator.nextObject() as? URL {
                if item.lastPathComponent == "SKILL.md" {
                    found.append(item.deletingLastPathComponent())
                    enumerator.skipDescendants()
                }
            }
        }
        return found
    }

    struct GitHubSpec: Equatable {
        var cloneURL: String
        var branch: String?
        var subpath: String?
    }

    nonisolated static func parseGitHubURL(_ raw: String) -> GitHubSpec? {
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return nil }

        // Shorthand: owner/repo
        if !trimmed.contains("://") && !trimmed.contains("github.com") {
            let parts = trimmed.split(separator: "/").map(String.init)
            guard parts.count == 2, !parts[0].isEmpty, !parts[1].isEmpty else { return nil }
            let repo = parts[1].hasSuffix(".git") ? String(parts[1].dropLast(4)) : parts[1]
            return GitHubSpec(cloneURL: "https://github.com/\(parts[0])/\(repo).git", branch: nil, subpath: nil)
        }

        guard let url = URL(string: trimmed),
              let host = url.host?.lowercased(),
              host == "github.com" || host == "www.github.com" else {
            return nil
        }

        let comps = url.pathComponents.filter { $0 != "/" }
        guard comps.count >= 2 else { return nil }
        let owner = comps[0]
        let repoRaw = comps[1]
        let repo = repoRaw.hasSuffix(".git") ? String(repoRaw.dropLast(4)) : repoRaw
        let cloneURL = "https://github.com/\(owner)/\(repo).git"

        if comps.count >= 4 && comps[2] == "tree" {
            let branch = comps[3]
            let subpath = comps.count > 4 ? comps.dropFirst(4).joined(separator: "/") : nil
            return GitHubSpec(cloneURL: cloneURL, branch: branch, subpath: subpath)
        }
        return GitHubSpec(cloneURL: cloneURL, branch: nil, subpath: nil)
    }

    private nonisolated static func runCommand(
        _ launchPath: String,
        arguments: [String]
    ) async throws -> (status: Int32, stdout: String, stderr: String) {
        try await Task.detached(priority: .userInitiated) {
            let process = Process()
            process.executableURL = URL(fileURLWithPath: launchPath)
            process.arguments = arguments

            let outPipe = Pipe()
            let errPipe = Pipe()
            process.standardOutput = outPipe
            process.standardError = errPipe

            try process.run()
            process.waitUntilExit()

            let outData = outPipe.fileHandleForReading.readDataToEndOfFile()
            let errData = errPipe.fileHandleForReading.readDataToEndOfFile()
            let stdout = String(data: outData, encoding: .utf8) ?? ""
            let stderr = String(data: errData, encoding: .utf8) ?? ""
            return (process.terminationStatus, stdout, stderr)
        }.value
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
