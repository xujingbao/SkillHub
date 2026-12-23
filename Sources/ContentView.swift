import AppKit
import SwiftUI

enum DocViewMode: String, CaseIterable, Identifiable {
    case preview
    case split
    case edit

    var id: String { rawValue }
}

struct ContentView: View {
    @EnvironmentObject private var store: SkillStore
    @ObservedObject private var updates = UpdateCenter.shared
    @Environment(\.openWindow) private var openWindow

    var body: some View {
        NavigationSplitView {
            SidebarView()
                .navigationSplitViewColumnWidth(min: 250, ideal: 280, max: 360)
        } detail: {
            VStack(spacing: 0) {
                if let err = store.errorMessage {
                    BannerBar(text: err, isError: true) {
                        store.errorMessage = nil
                    }
                } else if let msg = store.statusMessage {
                    BannerBar(text: msg, isError: false) {
                        store.statusMessage = nil
                    }
                }

                if let skill = store.selectedSkill {
                    SkillDetailView(skill: skill)
                } else {
                    ContentUnavailableView(
                        store.s("未选择 Skill", "No Skill Selected"),
                        systemImage: "square.stack.3d.up",
                        description: Text(store.s("在左侧选择一个 Skill，或按 ⌘N 新建。", "Select a skill in the sidebar, or press ⌘N to create one."))
                    )
                }
            }
        }
        .searchable(text: $store.searchText, placement: .sidebar, prompt: store.s("搜索 Skill 或来源…", "Search skills or agents…"))
        .toolbar {
            ToolbarItemGroup(placement: .primaryAction) {
                if case .available(let version, let url) = updates.state {
                    Button {
                        updates.open(url)
                    } label: {
                        Label(store.s("有新版 \(version)", "Update \(version)"), systemImage: "arrow.down.circle.fill")
                    }
                    .help(store.s("下载 SkillHub \(version)", "Download SkillHub \(version)"))
                }

                Button {
                    store.settingsTab = .agents
                    openWindow(id: "skillhub-settings")
                    NSApp.activate(ignoringOtherApps: true)
                } label: {
                    Label(
                        store.s("已检测 \(store.detectedAgentCount)", "\(store.detectedAgentCount) Agents"),
                        systemImage: "cpu"
                    )
                }
                .help(store.s(
                    "本机已检测到 \(store.detectedAgentCount)/\(store.builtInAgentTargets.count) 款 AI Agent",
                    "Detected \(store.detectedAgentCount)/\(store.builtInAgentTargets.count) local AI agents"
                ))

                if !store.allConflicts.isEmpty {
                    Button {
                        store.isShowingConflictSheet = true
                    } label: {
                        Label(
                            store.s("冲突 \(store.allConflicts.count)", "\(store.allConflicts.count) Conflicts"),
                            systemImage: "exclamationmark.triangle.fill"
                        )
                        .foregroundStyle(.orange)
                    }
                    .help(store.s("处理同名副本与失效软链接", "Resolve duplicate copies and broken symlinks"))
                }

                Button {
                    store.isShowingImportSheet = true
                } label: {
                    Label(store.s("导入", "Import"), systemImage: "square.and.arrow.down")
                }
                .help(store.s("从 GitHub / ZIP / 本地目录导入 Skill (⇧⌘I)", "Import from GitHub / ZIP / Folder (⇧⌘I)"))

                Button {
                    store.isShowingAddTargetSheet = true
                } label: {
                    Label(store.s("添加目录", "Add Folder"), systemImage: "folder.badge.plus")
                }
                .help(store.s("添加项目 skills 目录 (⇧⌘N)", "Add project skills folder (⇧⌘N)"))

                Button {
                    store.isShowingNewSkillSheet = true
                } label: {
                    Label(store.s("新建 Skill", "New Skill"), systemImage: "plus")
                }
                .help(store.s("新建 Skill (⌘N)", "New Skill (⌘N)"))

                Button {
                    store.rescanAgentsAndSkills()
                } label: {
                    Label(store.s("刷新", "Refresh"), systemImage: "arrow.clockwise")
                }
                .help(store.s("重新检测 Agent 与磁盘目录 (⌘R)", "Rescan agents & folders (⌘R)"))

                Button {
                    store.settingsTab = .general
                    openWindow(id: "skillhub-settings")
                    NSApp.activate(ignoringOtherApps: true)
                } label: {
                    Label(store.s("设置", "Settings"), systemImage: "gearshape")
                }
                .help(store.s("设置与关于 (⌘,)", "Settings & About (⌘,)"))
            }
        }
        .sheet(isPresented: $store.isShowingNewSkillSheet) {
            NewSkillSheet()
                .environmentObject(store)
        }
        .sheet(isPresented: $store.isShowingAddTargetSheet) {
            AddTargetSheet()
                .environmentObject(store)
        }
        .sheet(isPresented: $store.isShowingImportSheet) {
            ImportSkillSheet()
                .environmentObject(store)
        }
        .sheet(isPresented: $store.isShowingConflictSheet) {
            ConflictResolutionSheet()
                .environmentObject(store)
        }
    }
}

struct SidebarView: View {
    @EnvironmentObject private var store: SkillStore
    @State private var showBatchDeleteConfirm: Bool = false

    var body: some View {
        VStack(spacing: 0) {
            filterBar
            Divider()

            List(selection: $store.multiSelectedSkillIDs) {
                Section(store.s(
                    "统一库（\(store.canonicalShortPath)） · \(store.canonicalSkills.count)",
                    "Library (\(store.canonicalShortPath)) · \(store.canonicalSkills.count)"
                )) {
                    ForEach(store.canonicalSkills) { skill in
                        SkillRow(skill: skill)
                            .tag(skill.id)
                    }
                }

                if !store.pendingMigrationSkills.isEmpty {
                    Section {
                        ForEach(store.pendingMigrationSkills) { skill in
                            SkillRow(skill: skill)
                                .tag(skill.id)
                        }
                    } header: {
                        HStack {
                            Text(store.s(
                                "待归集（独立目录） · \(store.pendingMigrationSkills.count)",
                                "Uncollected · \(store.pendingMigrationSkills.count)"
                            ))
                            Spacer()
                            Button(store.s("全部归集", "Collect All")) {
                                store.collectAllPendingSkills()
                            }
                            .buttonStyle(.plain)
                            .font(.caption2.weight(.semibold))
                            .foregroundStyle(.orange)
                        }
                    }
                }

                Section {
                    ForEach(store.sidebarTargets) { target in
                        HStack(spacing: 8) {
                            TargetIconView(target: target, size: 17, dimmed: !target.isDetected)
                            VStack(alignment: .leading, spacing: 1) {
                                HStack(spacing: 5) {
                                    Text(store.targetDisplayName(target))
                                        .font(.callout)
                                        .lineLimit(1)
                                    if target.isBuiltIn && !target.isDetected {
                                        Text(store.s("未安装", "Not Found"))
                                            .font(.system(size: 9, weight: .medium))
                                            .foregroundStyle(.tertiary)
                                    }
                                }
                                Text(target.shortPath)
                                    .font(.caption2)
                                    .foregroundStyle(.tertiary)
                                    .lineLimit(1)
                                    .truncationMode(.middle)
                            }
                            Spacer()
                            if !target.isBuiltIn {
                                Button {
                                    store.removeCustomTarget(target)
                                } label: {
                                    Image(systemName: "xmark.circle.fill")
                                        .foregroundStyle(.tertiary)
                                }
                                .buttonStyle(.plain)
                                .help(store.s("移除该目录（不删除文件）", "Remove folder (keeps files on disk)"))
                            }
                        }
                        .padding(.vertical, 2)
                    }
                } header: {
                    HStack {
                        Text(store.s(
                            "已检测 Agent（\(store.detectedAgentCount)/\(store.builtInAgentTargets.count)）",
                            "Agents (\(store.detectedAgentCount)/\(store.builtInAgentTargets.count))"
                        ))
                        Spacer()
                        Button(store.showAllAgents ? store.s("仅已检测", "Detected") : store.s("全部", "All")) {
                            store.showAllAgents.toggle()
                        }
                        .buttonStyle(.plain)
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                    }
                }
            }
            .listStyle(.sidebar)
            .onChange(of: store.multiSelectedSkillIDs) { _, newSelection in
                if newSelection.count == 1, let only = newSelection.first {
                    store.selectedSkillID = only
                }
            }

            if store.multiSelectedSkillIDs.count > 1 {
                Divider()
                bulkActionBar
            }
        }
        .confirmationDialog(
            store.s("批量移至废纸篓？", "Move Selected to Trash?"),
            isPresented: $showBatchDeleteConfirm,
            titleVisibility: .visible
        ) {
            Button(
                store.s("删除选中的 \(store.multiSelectedSkillIDs.count) 个 Skill", "Trash \(store.multiSelectedSkillIDs.count) Skills"),
                role: .destructive
            ) {
                store.batchDeleteSkills(skillIDs: store.multiSelectedSkillIDs)
            }
            Button(store.s("取消", "Cancel"), role: .cancel) {}
        }
    }

    private var filterBar: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 6) {
                ForEach(SkillFilter.allCases) { filter in
                    let active = store.activeFilter == filter
                    Button {
                        store.activeFilter = filter
                    } label: {
                        Text(filterLabel(filter))
                            .font(.caption2.weight(active ? .semibold : .regular))
                            .padding(.horizontal, 8)
                            .padding(.vertical, 3)
                            .background(active ? Color.accentColor.opacity(0.2) : Color.secondary.opacity(0.1))
                            .foregroundStyle(active ? Color.accentColor : Color.secondary)
                            .clipShape(Capsule())
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding(.horizontal, 10)
            .padding(.vertical, 6)
        }
    }

    private func filterLabel(_ filter: SkillFilter) -> String {
        switch filter {
        case .all: return store.s("全部", "All")
        case .linked: return store.s("已链接", "Linked")
        case .unlinked: return store.s("未链接", "Unlinked")
        case .uncollected: return store.s("待归集", "Uncollected")
        case .conflicts: return store.s("冲突", "Conflicts")
        }
    }

    private var bulkActionBar: some View {
        HStack(spacing: 8) {
            Text(store.s("已选 \(store.multiSelectedSkillIDs.count) 项", "\(store.multiSelectedSkillIDs.count) selected"))
                .font(.caption.weight(.medium))
                .foregroundStyle(.secondary)
            Spacer()
            Menu {
                ForEach(store.sidebarTargets) { target in
                    Menu(store.targetShortAgentName(target)) {
                        Button(store.s("批量启用链接", "Link Selected")) {
                            store.batchToggleLink(skillIDs: store.multiSelectedSkillIDs, target: target, enable: true)
                        }
                        Button(store.s("批量停用链接", "Unlink Selected")) {
                            store.batchToggleLink(skillIDs: store.multiSelectedSkillIDs, target: target, enable: false)
                        }
                    }
                }
            } label: {
                Label(store.s("批量链接", "Link"), systemImage: "link")
                    .font(.caption)
            }
            .menuStyle(.borderlessButton)

            Button(role: .destructive) {
                showBatchDeleteConfirm = true
            } label: {
                Image(systemName: "trash")
                    .font(.caption)
            }
            .buttonStyle(.bordered)
            .controlSize(.small)
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 7)
        .background(Color(nsColor: .controlBackgroundColor))
    }
}

struct SkillRow: View {
    @EnvironmentObject private var store: SkillStore
    let skill: SkillItem

    var body: some View {
        VStack(alignment: .leading, spacing: 3) {
            HStack(spacing: 5) {
                Text(skill.displayTitle)
                    .font(.body.weight(.medium))
                    .lineLimit(1)
                if !skill.extraFiles.isEmpty {
                    Image(systemName: "folder.fill")
                        .font(.system(size: 10))
                        .foregroundStyle(.secondary)
                        .help(store.s("包含附属目录或文件", "Contains companion folders or files"))
                }
                if skill.hasConflict {
                    Image(systemName: "exclamationmark.triangle.fill")
                        .font(.system(size: 10))
                        .foregroundStyle(.orange)
                        .help(store.s("存在同名副本或失效软链", "Has duplicate copy or broken symlink"))
                }
                Spacer(minLength: 4)
                if skill.isCanonical {
                    Text("\(skill.activeLinkCount)")
                        .font(.caption2.weight(.semibold))
                        .padding(.horizontal, 6)
                        .padding(.vertical, 1)
                        .background(skill.activeLinkCount > 0 ? Color.accentColor.opacity(0.18) : Color.secondary.opacity(0.15))
                        .foregroundStyle(skill.activeLinkCount > 0 ? Color.accentColor : Color.secondary)
                        .clipShape(Capsule())
                } else {
                    HStack(spacing: 4) {
                        BrandBadgeIcon(brand: skill.sourceBrand, size: 11)
                        Text(skill.sourceTargetName)
                            .font(.caption2.weight(.medium))
                            .lineLimit(1)
                    }
                    .padding(.horizontal, 6)
                    .padding(.vertical, 2)
                    .background(Color.orange.opacity(0.15))
                    .foregroundStyle(.orange)
                    .clipShape(Capsule())
                }
            }
            if !skill.description.isEmpty {
                Text(skill.description)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .lineLimit(2)
            } else {
                Text(skill.isCanonical ? "\(store.canonicalShortPath)/\(skill.name)" : skill.folderURL.path)
                    .font(.caption)
                    .foregroundStyle(.tertiary)
                    .lineLimit(1)
                    .truncationMode(.middle)
            }
        }
        .padding(.vertical, 2)
    }
}

struct SkillDetailView: View {
    @EnvironmentObject private var store: SkillStore
    let skill: SkillItem

    @State private var fileTree: [SkillFileNode] = []
    @State private var selectedFileURL: URL = URL(fileURLWithPath: "/")
    @State private var showFileSidebar: Bool = true
    @State private var showTargetsSection: Bool = true
    @State private var viewMode: DocViewMode = .preview
    @State private var editorText: String = ""
    @State private var originalText: String = ""
    @State private var showDeleteConfirm: Bool = false

    @State private var pendingFileURL: URL?
    @State private var showUnsavedAlert: Bool = false

    @State private var createParentDir: URL?
    @State private var createIsDirectory: Bool = false
    @State private var createItemName: String = ""
    @State private var showCreatePrompt: Bool = false

    @State private var renameTargetURL: URL?
    @State private var renameItemName: String = ""
    @State private var showRenamePrompt: Bool = false

    private var isDirty: Bool { editorText != originalText }

    private var selectedNode: SkillFileNode? {
        findNode(in: fileTree, matching: selectedFileURL)
    }

    private var totalFileCount: Int {
        countFiles(in: fileTree)
    }

    private var validationIssues: [SkillValidationIssue] {
        guard selectedFileURL.lastPathComponent == "SKILL.md" else { return [] }
        return FrontmatterParser.validate(content: editorText, expectedSlug: skill.name, chinese: store.chinese)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            headerSection
                .padding(.horizontal, 20)
                .padding(.top, 14)
                .padding(.bottom, 12)

            Divider()

            ScrollView {
                VStack(alignment: .leading, spacing: 14) {
                    if !skill.isCanonical {
                        migrationBanner
                    }

                    targetsDisclosureSection

                    workspaceCard
                }
                .padding(18)
            }
        }
        .onAppear {
            initializeSkillWorkspace()
        }
        .onChange(of: skill.id) { _, _ in
            initializeSkillWorkspace()
        }
        .onChange(of: selectedFileURL) { _, newURL in
            loadSelectedFile(newURL)
        }
        .confirmationDialog(
            store.s("移至废纸篓？", "Move to Trash?"),
            isPresented: $showDeleteConfirm,
            titleVisibility: .visible
        ) {
            Button(store.s("删除「\(skill.name)」并清理软链接", "Move \"\(skill.name)\" to Trash & Unlink"), role: .destructive) {
                store.deleteSkill(skill)
            }
            Button(store.s("取消", "Cancel"), role: .cancel) {}
        } message: {
            Text(store.s(
                "该操作会将 \(skill.folderURL.path) 移至废纸篓，并移除各工具目录中指向它的软链接。",
                "Moves \(skill.folderURL.path) to the Trash and removes symlinks pointing to it."
            ))
        }
        .alert(
            store.s("有未保存的更改", "Unsaved Changes"),
            isPresented: $showUnsavedAlert
        ) {
            Button(store.s("保存并切换", "Save & Switch")) {
                store.saveTextFile(selectedFileURL, content: editorText)
                originalText = editorText
                refreshTree()
                if let next = pendingFileURL {
                    selectedFileURL = next
                    pendingFileURL = nil
                }
            }
            Button(store.s("放弃更改", "Discard Changes"), role: .destructive) {
                originalText = editorText
                if let next = pendingFileURL {
                    selectedFileURL = next
                    pendingFileURL = nil
                }
            }
            Button(store.s("取消", "Cancel"), role: .cancel) {
                pendingFileURL = nil
            }
        } message: {
            Text(store.s(
                "当前文件 \(selectedFileURL.lastPathComponent) 有未保存内容，是否在切换前保存？",
                "\(selectedFileURL.lastPathComponent) has unsaved changes. Save before switching?"
            ))
        }
        .alert(
            createIsDirectory ? store.s("新建文件夹", "New Folder") : store.s("新建文件", "New File"),
            isPresented: $showCreatePrompt
        ) {
            TextField(store.s("名称", "Name"), text: $createItemName)
            Button(store.s("创建", "Create")) {
                if let parent = createParentDir,
                   let created = store.createFileInSkill(parentDir: parent, name: createItemName, isDirectory: createIsDirectory) {
                    refreshTree()
                    if !createIsDirectory {
                        selectedFileURL = created
                    }
                }
                createItemName = ""
            }
            Button(store.s("取消", "Cancel"), role: .cancel) {
                createItemName = ""
            }
        }
        .alert(
            store.s("重命名", "Rename"),
            isPresented: $showRenamePrompt
        ) {
            TextField(store.s("新名称", "New Name"), text: $renameItemName)
            Button(store.s("确定", "Rename")) {
                if let target = renameTargetURL,
                   let renamed = store.renameFileInSkill(url: target, newName: renameItemName) {
                    refreshTree()
                    if selectedFileURL.standardizedFileURL.path == target.standardizedFileURL.path {
                        selectedFileURL = renamed
                    }
                }
                renameItemName = ""
            }
            Button(store.s("取消", "Cancel"), role: .cancel) {
                renameItemName = ""
            }
        }
    }

    private var headerSection: some View {
        HStack(alignment: .top, spacing: 12) {
            VStack(alignment: .leading, spacing: 5) {
                HStack(spacing: 8) {
                    Text(skill.name)
                        .font(.title2.weight(.semibold))
                    if skill.isCanonical {
                        Label(store.s("统一库", "Library"), systemImage: "checkmark.seal.fill")
                            .font(.caption.weight(.medium))
                            .foregroundStyle(.green)
                    } else {
                        HStack(spacing: 5) {
                            BrandBadgeIcon(brand: skill.sourceBrand, size: 13)
                            Text(store.s("独立目录 · \(skill.sourceTargetName)", "Standalone · \(skill.sourceTargetName)"))
                                .font(.caption.weight(.medium))
                                .foregroundStyle(.orange)
                        }
                    }
                    if isDirty {
                        Text(store.s("未保存", "Unsaved"))
                            .font(.caption2.weight(.semibold))
                            .padding(.horizontal, 6)
                            .padding(.vertical, 2)
                            .background(Color.orange.opacity(0.2))
                            .foregroundStyle(.orange)
                            .clipShape(Capsule())
                    }
                }

                Text(skill.folderURL.path)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .textSelection(.enabled)
            }

            Spacer()

            HStack(spacing: 8) {
                Menu {
                    Button(store.s("导出为 ZIP…", "Export as ZIP…")) {
                        store.exportSkillToZip(skill)
                    }
                    Button(store.s("复制安装命令", "Copy Install Command")) {
                        store.copyInstallCommand(for: skill)
                    }
                } label: {
                    Label(store.s("导出", "Export"), systemImage: "square.and.arrow.up")
                }
                .help(store.s("打包导出或复制安装命令", "Export as ZIP or copy install command"))

                Button {
                    store.revealInFinder(selectedFileURL)
                } label: {
                    Label(store.s("访达", "Finder"), systemImage: "folder")
                }
                .help(store.s("在访达中显示当前文件或目录", "Show in Finder"))

                Button {
                    store.openInDefaultEditor(selectedFileURL)
                } label: {
                    Label(store.s("外部打开", "Open Externally"), systemImage: "arrow.up.forward.app")
                }
                .help(store.s("用默认应用打开当前文件", "Open current file in default app"))

                Button(role: .destructive) {
                    showDeleteConfirm = true
                } label: {
                    Image(systemName: "trash")
                }
                .help(store.s("移至废纸篓", "Move to Trash"))
            }
            .buttonStyle(.bordered)
            .controlSize(.small)
        }
    }

    private var migrationBanner: some View {
        HStack(spacing: 12) {
            Image(systemName: "tray.and.arrow.down.fill")
                .font(.title3)
                .foregroundStyle(.orange)
            VStack(alignment: .leading, spacing: 2) {
                Text(store.s("此 Skill 尚未归集到统一库", "Not yet in your unified library"))
                    .font(.callout.weight(.semibold))
                Text(store.s(
                    "点击右侧按钮将整个目录移动到 \(store.canonicalShortPath)/\(skill.name)，并在原位置自动创建软链接。",
                    "Move the entire folder into \(store.canonicalShortPath)/\(skill.name) and keep a symlink at its original path."
                ))
                .font(.caption)
                .foregroundStyle(.secondary)
            }
            Spacer()
            Button(store.s("归集到统一库", "Collect to Library")) {
                store.migrateToCanonical(skill)
            }
            .buttonStyle(.borderedProminent)
            .tint(.orange)
        }
        .padding(14)
        .background(Color.orange.opacity(0.1))
        .clipShape(RoundedRectangle(cornerRadius: 10))
        .overlay(
            RoundedRectangle(cornerRadius: 10)
                .stroke(Color.orange.opacity(0.28), lineWidth: 1)
        )
    }

    private var targetsDisclosureSection: some View {
        let shownTargets = store.visibleTargets(for: skill)
        return DisclosureGroup(isExpanded: $showTargetsSection) {
            LazyVGrid(columns: [GridItem(.adaptive(minimum: 260), spacing: 10)], spacing: 10) {
                ForEach(shownTargets) { target in
                    let state = skill.targetStates[target.id] ?? .missing
                    TargetToggleCard(
                        title: store.targetDisplayName(target),
                        target: target,
                        state: state,
                        canToggle: skill.isCanonical,
                        chinese: store.chinese
                    ) {
                        store.toggleLink(skill: skill, target: target)
                    }
                }
            }
            .padding(.top, 8)
        } label: {
            HStack {
                Text(store.s("多端软链接状态", "Symlink Targets"))
                    .font(.headline)
                Text(store.s(
                    "· 已链接 \(skill.activeLinkCount) 端（已检测 \(store.detectedAgentCount)/\(store.builtInAgentTargets.count) 个 Agent）",
                    "· \(skill.activeLinkCount) linked (\(store.detectedAgentCount)/\(store.builtInAgentTargets.count) agents detected)"
                ))
                .font(.subheadline)
                .foregroundStyle(.secondary)
                Spacer()
                Button(
                    store.showAllAgents
                        ? store.s("仅显示已检测 Agent", "Show Detected Only")
                        : store.s("显示全部 \(store.builtInAgentTargets.count) 个 Agent", "Show All \(store.builtInAgentTargets.count) Agents")
                ) {
                    store.showAllAgents.toggle()
                }
                .buttonStyle(.link)
                .font(.caption)
            }
        }
    }

    // MARK: - Directory Tree + Preview / Edit Workspace

    private var workspaceCard: some View {
        let kind = selectedNode?.kind ?? .markdown
        let relPath = selectedNode?.relativePath ?? "SKILL.md"

        return VStack(spacing: 0) {
            // Top bar of workspace
            HStack(spacing: 10) {
                Button {
                    withAnimation(.easeInOut(duration: 0.16)) {
                        showFileSidebar.toggle()
                    }
                } label: {
                    HStack(spacing: 5) {
                        Image(systemName: "sidebar.left")
                        Text(store.s("目录 (\(totalFileCount))", "Files (\(totalFileCount))"))
                            .font(.caption.weight(.medium))
                    }
                }
                .buttonStyle(.bordered)
                .controlSize(.small)
                .help(store.s("展开或收起 Skill 目录树", "Toggle skill directory tree"))

                Divider()
                    .frame(height: 16)

                HStack(spacing: 5) {
                    Image(systemName: selectedNode?.iconName ?? "doc.richtext.fill")
                        .font(.caption)
                        .foregroundStyle(selectedNode?.iconColor ?? .secondary)
                    Text(relPath)
                        .font(.system(size: 12.5, weight: .medium, design: .monospaced))
                        .lineLimit(1)
                        .truncationMode(.middle)
                    if let sizeStr = selectedNode?.formattedSize {
                        Text("(\(sizeStr))")
                            .font(.caption2)
                            .foregroundStyle(.secondary)
                    }
                }

                if relPath != "SKILL.md" {
                    Button(store.s("回到 SKILL.md", "SKILL.md")) {
                        selectedFileURL = skill.skillFileURL
                    }
                    .buttonStyle(.link)
                    .font(.caption)
                }

                Spacer()

                // Mode switcher & Save actions
                switch kind {
                case .markdown:
                    Picker("", selection: $viewMode) {
                        Text(store.s("预览", "Preview")).tag(DocViewMode.preview)
                        Text(store.s("分栏", "Split")).tag(DocViewMode.split)
                        Text(store.s("编辑", "Edit")).tag(DocViewMode.edit)
                    }
                    .pickerStyle(.segmented)
                    .labelsHidden()
                    .frame(width: 174)
                    .controlSize(.small)

                case .textCode(let lang):
                    Text(lang.uppercased())
                        .font(.system(size: 10, weight: .semibold, design: .monospaced))
                        .padding(.horizontal, 6)
                        .padding(.vertical, 2)
                        .background(Color.secondary.opacity(0.14))
                        .foregroundStyle(.secondary)
                        .clipShape(Capsule())

                    Picker("", selection: Binding(
                        get: { viewMode == .edit ? DocViewMode.edit : DocViewMode.preview },
                        set: { viewMode = $0 }
                    )) {
                        Text(store.s("预览", "View")).tag(DocViewMode.preview)
                        Text(store.s("编辑", "Edit")).tag(DocViewMode.edit)
                    }
                    .pickerStyle(.segmented)
                    .labelsHidden()
                    .frame(width: 124)
                    .controlSize(.small)

                case .image, .binary:
                    EmptyView()
                }

                if isTextEditable(kind) {
                    if isDirty {
                        Button(store.s("还原", "Revert")) {
                            editorText = originalText
                        }
                        .controlSize(.small)
                    }
                    Button(store.s("保存", "Save")) {
                        store.saveTextFile(selectedFileURL, content: editorText)
                        originalText = editorText
                        refreshTree()
                    }
                    .buttonStyle(.borderedProminent)
                    .controlSize(.small)
                    .disabled(!isDirty)
                    .keyboardShortcut("s", modifiers: .command)
                }
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 9)
            .background(Color(nsColor: .controlBackgroundColor))

            Divider()

            if !validationIssues.isEmpty {
                VStack(alignment: .leading, spacing: 4) {
                    ForEach(validationIssues) { issue in
                        HStack(spacing: 6) {
                            Image(systemName: issue.severity == .error ? "xmark.octagon.fill" : "exclamationmark.triangle.fill")
                                .font(.caption)
                                .foregroundStyle(issue.severity == .error ? .red : .orange)
                            Text(issue.message)
                                .font(.caption)
                                .foregroundStyle(.primary)
                        }
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.horizontal, 12)
                .padding(.vertical, 7)
                .background(Color.orange.opacity(0.08))

                Divider()
            }

            // Main content area: optional left file tree + right preview/editor
            HStack(spacing: 0) {
                if showFileSidebar {
                    SkillFileTreeView(
                        rootURL: skill.folderURL,
                        nodes: fileTree,
                        selectedURL: Binding(
                            get: { selectedFileURL },
                            set: { nextURL in
                                guard nextURL.standardizedFileURL.path != selectedFileURL.standardizedFileURL.path else { return }
                                if isDirty {
                                    pendingFileURL = nextURL
                                    showUnsavedAlert = true
                                } else {
                                    selectedFileURL = nextURL
                                }
                            }
                        ),
                        chinese: store.chinese,
                        onReveal: { store.revealInFinder($0) },
                        onOpenExternal: { store.openInDefaultEditor($0) },
                        onCreateItem: { parentDir, isDir in
                            createParentDir = parentDir
                            createIsDirectory = isDir
                            createItemName = ""
                            showCreatePrompt = true
                        },
                        onRenameItem: { url in
                            renameTargetURL = url
                            renameItemName = url.lastPathComponent
                            showRenamePrompt = true
                        },
                        onDeleteItem: { url in
                            store.deleteFileInSkill(url: url)
                            refreshTree()
                            if selectedFileURL.standardizedFileURL.path == url.standardizedFileURL.path {
                                selectedFileURL = skill.skillFileURL
                            }
                        }
                    )
                    .frame(width: 228)
                    .background(Color(nsColor: .windowBackgroundColor).opacity(0.55))

                    Divider()
                }

                fileContentArea(kind: kind)
                    .frame(maxWidth: .infinity, minHeight: 460)
            }
            .frame(minHeight: 460, maxHeight: 680)
        }
        .clipShape(RoundedRectangle(cornerRadius: 10))
        .overlay(
            RoundedRectangle(cornerRadius: 10)
                .stroke(Color.secondary.opacity(0.22), lineWidth: 1)
        )
    }

    @ViewBuilder
    private func fileContentArea(kind: SkillFileKind) -> some View {
        switch kind {
        case .markdown:
            switch viewMode {
            case .preview:
                MarkdownPreviewView(content: editorText, chinese: store.chinese)
            case .edit:
                rawTextEditor
            case .split:
                HStack(spacing: 0) {
                    rawTextEditor
                        .frame(maxWidth: .infinity)
                    Divider()
                    MarkdownPreviewView(content: editorText, chinese: store.chinese)
                        .frame(maxWidth: .infinity)
                }
            }

        case .textCode(let lang):
            if viewMode == .edit {
                rawTextEditor
            } else {
                ScrollView {
                    CodeBlockCard(language: lang, code: editorText, chinese: store.chinese)
                        .padding(14)
                }
                .background(Color(nsColor: .textBackgroundColor))
            }

        case .image:
            ImageFilePreview(url: selectedFileURL, chinese: store.chinese)

        case .binary:
            VStack(spacing: 12) {
                Image(systemName: "doc.zipper")
                    .font(.system(size: 38))
                    .foregroundStyle(.secondary)
                Text(selectedFileURL.lastPathComponent)
                    .font(.headline)
                if let sizeStr = selectedNode?.formattedSize {
                    Text(sizeStr)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
                HStack(spacing: 10) {
                    Button(store.s("在访达中显示", "Show in Finder")) {
                        store.revealInFinder(selectedFileURL)
                    }
                    Button(store.s("用默认应用打开", "Open with Default App")) {
                        store.openInDefaultEditor(selectedFileURL)
                    }
                    .buttonStyle(.borderedProminent)
                }
                .controlSize(.small)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background(Color(nsColor: .textBackgroundColor))
        }
    }

    private var rawTextEditor: some View {
        TextEditor(text: $editorText)
            .font(.system(size: 13, design: .monospaced))
            .scrollContentBackground(.hidden)
            .padding(12)
            .background(Color(nsColor: .textBackgroundColor))
    }

    private func isTextEditable(_ kind: SkillFileKind) -> Bool {
        switch kind {
        case .markdown, .textCode: return true
        case .image, .binary: return false
        }
    }

    private func initializeSkillWorkspace() {
        refreshTree()
        // Auto-expand file tree whenever a skill contains extra files/folders
        showFileSidebar = !skill.extraFiles.isEmpty || totalFileCount > 1
        selectedFileURL = skill.skillFileURL
        loadSelectedFile(skill.skillFileURL)
    }

    private func refreshTree() {
        fileTree = SkillFileNode.buildTree(rootURL: skill.folderURL)
    }

    private func loadSelectedFile(_ url: URL) {
        let node = findNode(in: fileTree, matching: url)
        let kind = node?.kind ?? .markdown
        if isTextEditable(kind) {
            let content = store.readTextFile(url)
            originalText = content
            editorText = content
        } else {
            originalText = ""
            editorText = ""
        }
    }

    private func findNode(in nodes: [SkillFileNode], matching url: URL) -> SkillFileNode? {
        let target = url.standardizedFileURL.path
        for node in nodes {
            if node.url.standardizedFileURL.path == target {
                return node
            }
            if let children = node.children, let found = findNode(in: children, matching: url) {
                return found
            }
        }
        return nil
    }

    private func countFiles(in nodes: [SkillFileNode]) -> Int {
        var total = 0
        for node in nodes {
            if node.isDirectory {
                total += countFiles(in: node.children ?? [])
            } else {
                total += 1
            }
        }
        return total
    }
}

private struct ImageFilePreview: View {
    let url: URL
    let chinese: Bool

    var body: some View {
        let nsImage = NSImage(contentsOf: url)
        VStack(spacing: 12) {
            if let nsImage {
                Image(nsImage: nsImage)
                    .resizable()
                    .scaledToFit()
                    .frame(maxWidth: 520, maxHeight: 380)
                    .padding(16)
                    .background(
                        RoundedRectangle(cornerRadius: 10)
                            .fill(Color.secondary.opacity(0.08))
                    )
                let rep = nsImage.representations.first
                if let w = rep?.pixelsWide, let h = rep?.pixelsHigh, w > 0, h > 0 {
                    Text("\(w) × \(h) px")
                        .font(.caption.monospacedDigit())
                        .foregroundStyle(.secondary)
                }
            } else {
                Text(chinese ? "无法预览该图片" : "Unable to preview image")
                    .foregroundStyle(.secondary)
            }
        }
        .padding(20)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(Color(nsColor: .textBackgroundColor))
    }
}

struct TargetToggleCard: View {
    let title: String
    let target: SkillTarget
    let state: LinkState
    let canToggle: Bool
    let chinese: Bool
    let onToggle: () -> Void

    private var isLinked: Bool {
        if case .linked = state { return true }
        return false
    }

    private var badgeText: String {
        switch state {
        case .linked: return chinese ? "已链接" : "Linked"
        case .linkedOther: return chinese ? "外部链接" : "External"
        case .broken: return chinese ? "失效软链" : "Broken"
        case .independent: return chinese ? "独立副本" : "Copy"
        case .missing:
            if target.isBuiltIn && !target.isDetected {
                return chinese ? "未检测到" : "Not Installed"
            }
            return chinese ? "未启用" : "Off"
        }
    }

    private var badgeColor: Color {
        switch state {
        case .linked: return .green
        case .linkedOther: return .blue
        case .broken: return .red
        case .independent: return .orange
        case .missing: return .secondary
        }
    }

    var body: some View {
        HStack(spacing: 10) {
            TargetIconView(
                target: target,
                size: 22,
                dimmed: !isLinked && target.isBuiltIn && !target.isDetected
            )
            .frame(width: 26, height: 26)

            VStack(alignment: .leading, spacing: 2) {
                HStack(spacing: 6) {
                    Text(title)
                        .font(.callout.weight(.medium))
                        .lineLimit(1)
                    Text(badgeText)
                        .font(.caption2.weight(.medium))
                        .padding(.horizontal, 5)
                        .padding(.vertical, 1)
                        .background(badgeColor.opacity(0.16))
                        .foregroundStyle(badgeColor)
                        .clipShape(Capsule())
                }
                Text(target.shortPath)
                    .font(.caption2)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
                    .truncationMode(.middle)
            }

            Spacer()

            Toggle("", isOn: Binding(
                get: { isLinked },
                set: { _ in onToggle() }
            ))
            .labelsHidden()
            .toggleStyle(.switch)
            .controlSize(.small)
            .disabled(!canToggle || state == .independent)
        }
        .padding(12)
        .background(Color(nsColor: .controlBackgroundColor))
        .clipShape(RoundedRectangle(cornerRadius: 10))
        .overlay(
            RoundedRectangle(cornerRadius: 10)
                .stroke(isLinked ? Color.green.opacity(0.35) : Color.secondary.opacity(0.16), lineWidth: 1)
        )
    }
}

struct BannerBar: View {
    let text: String
    let isError: Bool
    let onDismiss: () -> Void

    var body: some View {
        HStack(spacing: 8) {
            Image(systemName: isError ? "exclamationmark.octagon.fill" : "checkmark.circle.fill")
                .foregroundStyle(isError ? .red : .green)
            Text(text)
                .font(.callout)
            Spacer()
            Button {
                onDismiss()
            } label: {
                Image(systemName: "xmark")
                    .font(.caption)
            }
            .buttonStyle(.plain)
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 8)
        .background((isError ? Color.red : Color.green).opacity(0.12))
    }
}
