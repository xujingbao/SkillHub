import SwiftUI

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
    }
}

struct SidebarView: View {
    @EnvironmentObject private var store: SkillStore

    var body: some View {
        List(selection: $store.selectedSkillID) {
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
                Section(store.s(
                    "待归集（独立目录） · \(store.pendingMigrationSkills.count)",
                    "Uncollected · \(store.pendingMigrationSkills.count)"
                )) {
                    ForEach(store.pendingMigrationSkills) { skill in
                        SkillRow(skill: skill)
                            .tag(skill.id)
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
    }
}

struct SkillRow: View {
    @EnvironmentObject private var store: SkillStore
    let skill: SkillItem

    var body: some View {
        VStack(alignment: .leading, spacing: 3) {
            HStack(spacing: 6) {
                Text(skill.displayTitle)
                    .font(.body.weight(.medium))
                    .lineLimit(1)
                Spacer()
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

    @State private var editorText: String = ""
    @State private var originalText: String = ""
    @State private var showDeleteConfirm: Bool = false

    private var isDirty: Bool { editorText != originalText }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            headerSection
                .padding(.horizontal, 20)
                .padding(.top, 16)
                .padding(.bottom, 12)

            Divider()

            ScrollView {
                VStack(alignment: .leading, spacing: 18) {
                    if !skill.isCanonical {
                        migrationBanner
                    }

                    targetsSection

                    if !skill.extraFiles.isEmpty {
                        extraFilesSection
                    }

                    editorSection
                }
                .padding(20)
            }
        }
        .onAppear { loadFile() }
        .onChange(of: skill.id) { _, _ in loadFile() }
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
    }

    private var headerSection: some View {
        HStack(alignment: .top, spacing: 12) {
            VStack(alignment: .leading, spacing: 6) {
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

                Text(skill.skillFileURL.path)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .textSelection(.enabled)
            }

            Spacer()

            HStack(spacing: 8) {
                Button {
                    store.revealInFinder(skill.folderURL)
                } label: {
                    Label(store.s("访达", "Finder"), systemImage: "folder")
                }
                .help(store.s("在访达中显示", "Show in Finder"))

                Button {
                    store.openInDefaultEditor(skill.skillFileURL)
                } label: {
                    Label(store.s("外部打开", "Open Externally"), systemImage: "arrow.up.forward.app")
                }
                .help(store.s("用默认编辑器打开 SKILL.md", "Open SKILL.md in default editor"))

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
                    "点击右侧按钮将它移动到 \(store.canonicalShortPath)/\(skill.name)，并在原位置自动创建软链接。",
                    "Move it into \(store.canonicalShortPath)/\(skill.name) and automatically keep a symlink at its original path."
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

    private var targetsSection: some View {
        let shownTargets = store.visibleTargets(for: skill)
        return VStack(alignment: .leading, spacing: 10) {
            HStack {
                Text(store.s("多端软链接状态", "Symlink Targets"))
                    .font(.headline)
                Text(store.s(
                    "（已检测 \(store.detectedAgentCount)/\(store.builtInAgentTargets.count) 个 Agent）",
                    "(\(store.detectedAgentCount)/\(store.builtInAgentTargets.count) agents detected)"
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

            LazyVGrid(columns: [GridItem(.adaptive(minimum: 265), spacing: 10)], spacing: 10) {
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
        }
    }

    private var extraFilesSection: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(store.s("附属文件 / 目录", "Companion Files"))
                .font(.headline)
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 8) {
                    ForEach(skill.extraFiles, id: \.self) { file in
                        Label(file, systemImage: "doc.fill")
                            .font(.caption)
                            .padding(.horizontal, 8)
                            .padding(.vertical, 4)
                            .background(Color.secondary.opacity(0.12))
                            .clipShape(RoundedRectangle(cornerRadius: 6))
                    }
                }
            }
        }
    }

    private var editorSection: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Text(store.s("SKILL.md 编辑", "SKILL.md Editor"))
                    .font(.headline)
                Spacer()
                if isDirty {
                    Button(store.s("还原", "Revert")) {
                        editorText = originalText
                    }
                    .controlSize(.small)
                }
                Button(store.s("保存", "Save")) {
                    store.saveSkillContent(skill, content: editorText)
                    originalText = editorText
                }
                .buttonStyle(.borderedProminent)
                .controlSize(.small)
                .disabled(!isDirty)
                .keyboardShortcut("s", modifiers: .command)
            }

            TextEditor(text: $editorText)
                .font(.system(size: 13, design: .monospaced))
                .scrollContentBackground(.hidden)
                .padding(10)
                .frame(minHeight: 340)
                .background(Color(nsColor: .textBackgroundColor))
                .clipShape(RoundedRectangle(cornerRadius: 8))
                .overlay(
                    RoundedRectangle(cornerRadius: 8)
                        .stroke(Color.secondary.opacity(0.22), lineWidth: 1)
                )
        }
    }

    private func loadFile() {
        let content = store.readSkillContent(skill)
        originalText = content
        editorText = content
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
