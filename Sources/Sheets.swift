import SwiftUI
import AppKit

struct NewSkillSheet: View {
    @EnvironmentObject private var store: SkillStore
    @Environment(\.dismiss) private var dismiss

    @State private var name = ""
    @State private var description = ""
    @State private var template: SkillTemplate = .basic
    @State private var selectedTargets: Set<String> = ["antigravity-global"]

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            Text(store.s("新建 Skill", "New Skill"))
                .font(.title2.weight(.semibold))

            Text(store.s(
                "新 Skill 将创建在统一库 \(store.canonicalShortPath)/<名称>/SKILL.md 中，并可立即软链到选中的工具目录。",
                "Creates \(store.canonicalShortPath)/<name>/SKILL.md and links it to any selected target folders."
            ))
            .font(.callout)
            .foregroundStyle(.secondary)

            Form {
                TextField(store.s("名称（英文/数字/连字符）", "Name (letters, numbers, hyphens)"), text: $name)
                    .textFieldStyle(.roundedBorder)
                TextField(store.s("描述（触发场景）", "Description (when to use)"), text: $description, axis: .vertical)
                    .lineLimit(2...4)
                    .textFieldStyle(.roundedBorder)

                Picker(store.s("目录模板", "Template"), selection: $template) {
                    Text(store.s("基础（仅 SKILL.md）", "Basic (SKILL.md only)")).tag(SkillTemplate.basic)
                    Text(store.s("脚本（含 scripts/run.sh）", "With Scripts (scripts/run.sh)")).tag(SkillTemplate.withScripts)
                    Text(store.s("完整（含 scripts/ + references/ + templates/）", "Full (scripts/ + references/ + templates/)")).tag(SkillTemplate.full)
                }

                Section(store.s("创建后立即启用到", "Link immediately to")) {
                    ForEach(store.sidebarTargets) { target in
                        Toggle(isOn: Binding(
                            get: { selectedTargets.contains(target.id) },
                            set: { on in
                                if on { selectedTargets.insert(target.id) }
                                else { selectedTargets.remove(target.id) }
                            }
                        )) {
                            HStack(spacing: 8) {
                                TargetIconView(target: target, size: 16)
                                VStack(alignment: .leading, spacing: 1) {
                                    Text(store.targetDisplayName(target))
                                    Text(target.shortPath)
                                        .font(.caption2)
                                        .foregroundStyle(.secondary)
                                }
                            }
                        }
                    }
                }
            }
            .formStyle(.grouped)

            HStack {
                Spacer()
                Button(store.s("取消", "Cancel")) { dismiss() }
                    .keyboardShortcut(.cancelAction)
                Button(store.s("创建", "Create")) {
                    store.createSkill(
                        rawName: name,
                        description: description,
                        initialTargetIDs: selectedTargets,
                        template: template
                    )
                    dismiss()
                }
                .buttonStyle(.borderedProminent)
                .disabled(name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                .keyboardShortcut(.defaultAction)
            }
        }
        .padding(20)
        .frame(width: 520, height: 560)
    }
}

struct AddTargetSheet: View {
    @EnvironmentObject private var store: SkillStore
    @Environment(\.dismiss) private var dismiss

    @State private var name = ""
    @State private var path = ""

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            Text(store.s("添加项目 Skills 目录", "Add Project Skills Folder"))
                .font(.title2.weight(.semibold))

            Text(store.s(
                "例如某项目的 .cursor/skills、.claude/skills 或 .agents/skills 目录。添加后会自动匹配对应品牌图标，并可按项目一键启停软链接。",
                "Add a project’s .cursor/skills, .claude/skills, or .agents/skills folder to toggle skill symlinks per project."
            ))
            .font(.callout)
            .foregroundStyle(.secondary)

            Form {
                TextField(store.s("显示名称（如 MyApp 项目）", "Display Name (e.g. MyApp)"), text: $name)
                    .textFieldStyle(.roundedBorder)
                HStack {
                    TextField(store.s("目录路径", "Folder Path"), text: $path)
                        .textFieldStyle(.roundedBorder)
                    Button(store.s("选择…", "Choose…")) {
                        chooseFolder()
                    }
                }
            }
            .formStyle(.grouped)

            HStack {
                Spacer()
                Button(store.s("取消", "Cancel")) { dismiss() }
                    .keyboardShortcut(.cancelAction)
                Button(store.s("添加", "Add")) {
                    store.addCustomTarget(name: name, path: path)
                    dismiss()
                }
                .buttonStyle(.borderedProminent)
                .disabled(path.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                .keyboardShortcut(.defaultAction)
            }
        }
        .padding(20)
        .frame(width: 500)
    }

    private func chooseFolder() {
        let panel = NSOpenPanel()
        panel.canChooseDirectories = true
        panel.canChooseFiles = false
        panel.canCreateDirectories = true
        panel.allowsMultipleSelection = false
        panel.showsHiddenFiles = true
        panel.prompt = store.s("选择 Skills 目录", "Select Skills Folder")
        if panel.runModal() == .OK, let url = panel.url {
            path = url.path
            if name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                let project = url.deletingLastPathComponent().deletingLastPathComponent().lastPathComponent
                let suffix = store.s(" 项目", "")
                name = project.isEmpty ? url.lastPathComponent : "\(project)\(suffix)"
            }
        }
    }
}

struct ImportSkillSheet: View {
    enum SourceMode: String, CaseIterable, Identifiable {
        case github
        case zip
        case folder

        var id: String { rawValue }
    }

    @EnvironmentObject private var store: SkillStore
    @Environment(\.dismiss) private var dismiss

    @State private var mode: SourceMode = .github
    @State private var githubURL: String = ""
    @State private var chosenURL: URL?
    @State private var selectedTargets: Set<String> = ["antigravity-global"]

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            Text(store.s("导入 Skill", "Import Skill"))
                .font(.title2.weight(.semibold))

            Picker("", selection: $mode) {
                Text("GitHub").tag(SourceMode.github)
                Text(store.s("ZIP 压缩包", "ZIP Archive")).tag(SourceMode.zip)
                Text(store.s("本地目录", "Local Folder")).tag(SourceMode.folder)
            }
            .pickerStyle(.segmented)
            .labelsHidden()

            Form {
                switch mode {
                case .github:
                    TextField(
                        store.s("GitHub 地址（如 owner/repo 或 tree 子目录链接）", "GitHub URL (e.g. owner/repo or tree/main/skills/my-skill)"),
                        text: $githubURL
                    )
                    .textFieldStyle(.roundedBorder)
                    Text(store.s(
                        "将自动浅克隆仓库并扫描包含 SKILL.md 的目录导入统一库。",
                        "Shallow-clones the repo and imports folders containing SKILL.md."
                    ))
                    .font(.caption)
                    .foregroundStyle(.secondary)

                case .zip:
                    HStack {
                        Text(chosenURL?.lastPathComponent ?? store.s("未选择 .zip 文件", "No .zip file selected"))
                            .foregroundStyle(chosenURL == nil ? .secondary : .primary)
                            .lineLimit(1)
                            .truncationMode(.middle)
                        Spacer()
                        Button(store.s("选择 ZIP…", "Choose ZIP…")) {
                            chooseZip()
                        }
                    }

                case .folder:
                    HStack {
                        Text(chosenURL?.path ?? store.s("未选择本地目录", "No folder selected"))
                            .foregroundStyle(chosenURL == nil ? .secondary : .primary)
                            .lineLimit(1)
                            .truncationMode(.middle)
                        Spacer()
                        Button(store.s("选择目录…", "Choose Folder…")) {
                            chooseFolder()
                        }
                    }
                }

                Section(store.s("导入后自动启用到", "Link after import")) {
                    ForEach(store.sidebarTargets) { target in
                        Toggle(isOn: Binding(
                            get: { selectedTargets.contains(target.id) },
                            set: { on in
                                if on { selectedTargets.insert(target.id) }
                                else { selectedTargets.remove(target.id) }
                            }
                        )) {
                            HStack(spacing: 8) {
                                TargetIconView(target: target, size: 16)
                                Text(store.targetDisplayName(target))
                            }
                        }
                    }
                }
            }
            .formStyle(.grouped)

            HStack {
                if store.isImporting {
                    ProgressView()
                        .controlSize(.small)
                    Text(store.s("正在导入…", "Importing…"))
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
                Spacer()
                Button(store.s("取消", "Cancel")) { dismiss() }
                    .keyboardShortcut(.cancelAction)
                Button(store.s("开始导入", "Import")) {
                    runImport()
                }
                .buttonStyle(.borderedProminent)
                .disabled(!canImport || store.isImporting)
                .keyboardShortcut(.defaultAction)
            }
        }
        .padding(20)
        .frame(width: 520, height: 500)
    }

    private var canImport: Bool {
        switch mode {
        case .github:
            return !githubURL.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
        case .zip, .folder:
            return chosenURL != nil
        }
    }

    private func chooseZip() {
        let panel = NSOpenPanel()
        panel.canChooseDirectories = false
        panel.canChooseFiles = true
        panel.allowedContentTypes = [.zip]
        panel.allowsMultipleSelection = false
        if panel.runModal() == .OK {
            chosenURL = panel.url
        }
    }

    private func chooseFolder() {
        let panel = NSOpenPanel()
        panel.canChooseDirectories = true
        panel.canChooseFiles = false
        panel.allowsMultipleSelection = false
        panel.showsHiddenFiles = true
        if panel.runModal() == .OK {
            chosenURL = panel.url
        }
    }

    private func runImport() {
        switch mode {
        case .github:
            store.importFromGitHub(urlString: githubURL, initialTargetIDs: selectedTargets)
        case .zip:
            if let url = chosenURL {
                store.importFromZip(url, initialTargetIDs: selectedTargets)
            }
        case .folder:
            if let url = chosenURL {
                store.importFromLocalFolder(url, initialTargetIDs: selectedTargets)
            }
        }
        dismiss()
    }
}

struct ConflictResolutionSheet: View {
    @EnvironmentObject private var store: SkillStore
    @Environment(\.dismiss) private var dismiss

    @State private var renameInputs: [String: String] = [:]
    @State private var expandedDiffID: String?

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack {
                VStack(alignment: .leading, spacing: 2) {
                    Text(store.s("冲突与断链处理", "Conflicts & Broken Links"))
                        .font(.title2.weight(.semibold))
                    Text(store.s(
                        "检测到 \(store.allConflicts.count) 项异常：同名独立副本、外部链接或失效软链接。",
                        "Found \(store.allConflicts.count) issue(s): duplicate copies, external links, or broken symlinks."
                    ))
                    .font(.callout)
                    .foregroundStyle(.secondary)
                }
                Spacer()
                if store.allConflicts.contains(where: {
                    if case .brokenLink = $0.kind { return true }
                    return false
                }) {
                    Button(store.s("一键修复全部断链", "Repair All Broken")) {
                        store.repairAllBrokenLinks()
                    }
                    .buttonStyle(.borderedProminent)
                }
            }

            if store.allConflicts.isEmpty {
                ContentUnavailableView(
                    store.s("暂无冲突", "No Conflicts"),
                    systemImage: "checkmark.seal.fill",
                    description: Text(store.s("所有软链接与目录状态正常。", "All symlinks and folders are healthy."))
                )
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
                ScrollView {
                    VStack(spacing: 12) {
                        ForEach(store.allConflicts) { conflict in
                            conflictCard(conflict)
                        }
                    }
                }
            }

            HStack {
                Spacer()
                Button(store.s("完成", "Done")) { dismiss() }
                    .keyboardShortcut(.defaultAction)
            }
        }
        .padding(20)
        .frame(width: 680, height: 540)
    }

    @ViewBuilder
    private func conflictCard(_ conflict: SkillConflict) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 8) {
                TargetIconView(target: conflict.target, size: 18)
                Text(conflict.skillName)
                    .font(.headline)
                Text("·")
                    .foregroundStyle(.secondary)
                Text(store.targetDisplayName(conflict.target))
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                Spacer()
                kindBadge(conflict.kind)
            }

            switch conflict.kind {
            case .independentCopy:
                HStack(spacing: 8) {
                    Button(store.s("保留统一库（移走副本并链接）", "Keep Library (Trash Copy & Link)")) {
                        store.resolveConflictUseCanonical(conflict)
                    }
                    Button(store.s("用此副本覆盖统一库", "Overwrite Library with Copy")) {
                        store.resolveConflictOverwriteCanonical(conflict)
                    }
                    Button(expandedDiffID == conflict.id ? store.s("收起对比", "Hide Diff") : store.s("对比 SKILL.md", "Compare SKILL.md")) {
                        expandedDiffID = expandedDiffID == conflict.id ? nil : conflict.id
                    }
                }
                .buttonStyle(.bordered)
                .controlSize(.small)

                HStack(spacing: 8) {
                    TextField(
                        store.s("或重命名为新名称…", "Or rename copy to…"),
                        text: Binding(
                            get: { renameInputs[conflict.id] ?? "\(conflict.skillName)-local" },
                            set: { renameInputs[conflict.id] = $0 }
                        )
                    )
                    .textFieldStyle(.roundedBorder)
                    Button(store.s("重命名副本", "Rename Copy")) {
                        let next = renameInputs[conflict.id] ?? "\(conflict.skillName)-local"
                        store.resolveConflictRenameIndependent(conflict, newName: next)
                    }
                    .controlSize(.small)
                }

                if expandedDiffID == conflict.id {
                    diffPreview(conflict)
                }

            case .brokenLink(let dest), .externalLink(let dest):
                Text(store.s("当前指向：\(dest)", "Currently points to: \(dest)"))
                    .font(.caption.monospaced())
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
                    .truncationMode(.middle)
                HStack {
                    Button(store.s("指向统一库", "Point to Library")) {
                        store.resolveConflictUseCanonical(conflict)
                    }
                    .buttonStyle(.borderedProminent)
                    .controlSize(.small)
                }
            }
        }
        .padding(12)
        .background(Color(nsColor: .controlBackgroundColor))
        .clipShape(RoundedRectangle(cornerRadius: 10))
        .overlay(
            RoundedRectangle(cornerRadius: 10)
                .stroke(Color.secondary.opacity(0.2), lineWidth: 1)
        )
    }

    @ViewBuilder
    private func kindBadge(_ kind: SkillConflict.Kind) -> some View {
        let (label, color): (String, Color) = {
            switch kind {
            case .independentCopy: return (store.s("同名独立副本", "Duplicate Copy"), .orange)
            case .brokenLink: return (store.s("失效软链", "Broken Link"), .red)
            case .externalLink: return (store.s("外部软链", "External Link"), .blue)
            }
        }()
        Text(label)
            .font(.caption2.weight(.semibold))
            .padding(.horizontal, 7)
            .padding(.vertical, 2)
            .background(color.opacity(0.16))
            .foregroundStyle(color)
            .clipShape(Capsule())
    }

    private func diffPreview(_ conflict: SkillConflict) -> some View {
        let libText = store.readTextFile(conflict.canonicalFolderURL.appendingPathComponent("SKILL.md"))
        let copyText = store.readTextFile(conflict.targetEntryURL.appendingPathComponent("SKILL.md"))
        return HStack(alignment: .top, spacing: 8) {
            VStack(alignment: .leading, spacing: 4) {
                Text(store.s("统一库版本", "Library"))
                    .font(.caption2.weight(.semibold))
                    .foregroundStyle(.secondary)
                ScrollView {
                    Text(libText)
                        .font(.system(size: 11, design: .monospaced))
                        .frame(maxWidth: .infinity, alignment: .leading)
                }
                .frame(height: 130)
                .padding(6)
                .background(Color(nsColor: .textBackgroundColor))
                .clipShape(RoundedRectangle(cornerRadius: 6))
            }
            VStack(alignment: .leading, spacing: 4) {
                Text(store.targetShortAgentName(conflict.target))
                    .font(.caption2.weight(.semibold))
                    .foregroundStyle(.secondary)
                ScrollView {
                    Text(copyText)
                        .font(.system(size: 11, design: .monospaced))
                        .frame(maxWidth: .infinity, alignment: .leading)
                }
                .frame(height: 130)
                .padding(6)
                .background(Color(nsColor: .textBackgroundColor))
                .clipShape(RoundedRectangle(cornerRadius: 6))
            }
        }
    }
}
