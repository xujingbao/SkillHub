import SwiftUI
import AppKit

struct NewSkillSheet: View {
    @EnvironmentObject private var store: SkillStore
    @Environment(\.dismiss) private var dismiss

    @State private var name = ""
    @State private var description = ""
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
                        initialTargetIDs: selectedTargets
                    )
                    dismiss()
                }
                .buttonStyle(.borderedProminent)
                .disabled(name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                .keyboardShortcut(.defaultAction)
            }
        }
        .padding(20)
        .frame(width: 500, height: 520)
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
