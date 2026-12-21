import AppKit
import SwiftUI

struct SettingsWindowView: View {
    @EnvironmentObject private var store: SkillStore
    @State private var aboutEntry = 0

    var body: some View {
        TabView(selection: $store.settingsTab) {
            generalPage
                .tag(SettingsTab.general)
                .tabItem { Label(store.s("设置", "Settings"), systemImage: "gearshape") }

            aboutPage
                .id(aboutEntry)
                .tag(SettingsTab.about)
                .tabItem { Label(store.s("关于", "About"), systemImage: "info.circle") }
        }
        .frame(width: 500, height: 590)
        .preferredColorScheme(store.theme.colorScheme)
        .onAppear {
            store.theme.apply()
        }
        .onChange(of: store.settingsTab) { _, next in
            if next == .about { aboutEntry += 1 }
        }
        .onChange(of: store.languageChoice) { _, _ in
            aboutEntry += 1
        }
    }

    private var generalPage: some View {
        Form {
            Section {
                Picker(store.s("语言", "Language"), selection: $store.languageChoice) {
                    Text(store.s("跟随系统", "System")).tag(LanguageChoice.system)
                    Text("中文").tag(LanguageChoice.zh)
                    Text("English").tag(LanguageChoice.en)
                }
                Picker(store.s("主题", "Theme"), selection: $store.theme) {
                    Text(store.s("跟随系统", "System")).tag(ThemeChoice.system)
                    Text(store.s("亮色", "Light")).tag(ThemeChoice.light)
                    Text(store.s("暗色", "Dark")).tag(ThemeChoice.dark)
                }
            }

            Section {
                LabeledContent(store.s("路径", "Folder")) {
                    Text(store.canonicalShortPath)
                        .font(.callout.monospaced())
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                        .truncationMode(.middle)
                }
                HStack(spacing: 8) {
                    Button(store.s("在访达中显示", "Show in Finder")) {
                        store.revealInFinder(store.canonicalURL)
                    }
                    Button(store.s("更改目录…", "Change…")) {
                        chooseCanonicalFolder()
                    }
                    if store.hasCustomCanonicalPath {
                        Button(store.s("恢复默认", "Reset")) {
                            store.resetCanonicalDirectory()
                        }
                    }
                }
                .controlSize(.small)
            } header: {
                Text(store.s("统一库", "Skill Library"))
            } footer: {
                Text(store.s(
                    "所有归集后的 Skill 都以真实目录保存在统一库中，各 AI 工具通过软链接引用同一份文件。",
                    "Canonical skills live here as plain folders. Each AI tool links to the same source via symlinks."
                ))
            }

            Section {
                ForEach(store.targets) { target in
                    HStack(spacing: 10) {
                        Image(systemName: target.icon)
                            .foregroundStyle(.secondary)
                            .frame(width: 18)
                        VStack(alignment: .leading, spacing: 1) {
                            Text(store.targetDisplayName(target))
                            Text(target.shortPath)
                                .font(.caption2.monospaced())
                                .foregroundStyle(.secondary)
                                .lineLimit(1)
                                .truncationMode(.middle)
                        }
                        Spacer()
                        Button {
                            store.revealInFinder(target.expandedURL)
                        } label: {
                            Image(systemName: "folder")
                        }
                        .buttonStyle(.borderless)
                        .help(store.s("在访达中显示", "Show in Finder"))

                        if !target.isBuiltIn {
                            Button {
                                store.removeCustomTarget(target)
                            } label: {
                                Image(systemName: "minus.circle.fill")
                                    .foregroundStyle(.secondary)
                            }
                            .buttonStyle(.borderless)
                            .help(store.s("移除此目录（不删除磁盘文件）", "Remove from list (keeps files on disk)"))
                        }
                    }
                }
                Button(store.s("添加项目 Skills 目录…", "Add Project Skills Folder…")) {
                    store.isShowingAddTargetSheet = true
                }
                .controlSize(.small)
            } header: {
                Text(store.s("目标目录", "Target Directories"))
            }

            Section {
                Toggle(store.s("启动时自动检查更新", "Check for updates automatically"), isOn: $store.autoCheckUpdates)
            } footer: {
                Text(store.s(
                    "从 uecstudio.com 检查新版本，不收集任何本地文件信息。",
                    "Checks uecstudio.com for new releases. Local skill files never leave your Mac."
                ))
            }
        }
        .formStyle(.grouped)
    }

    private var aboutPage: some View {
        VStack(spacing: 10) {
            Spacer(minLength: 0)

            Image(nsImage: appIcon)
                .resizable()
                .frame(width: 96, height: 96)
                .clipShape(RoundedRectangle(cornerRadius: 22, style: .continuous))

            Text("SkillHub")
                .font(.title.weight(.semibold))

            HStack(spacing: 8) {
                Text(store.chinese ? "版本 \(appVersion)" : "Version \(appVersion)")
                    .foregroundStyle(.secondary)
                Text("·")
                    .foregroundStyle(.tertiary)
                Text(store.s("MIT 开源", "Open Source · MIT"))
                    .font(.caption.weight(.medium))
                    .padding(.horizontal, 7)
                    .padding(.vertical, 2)
                    .background(Color.secondary.opacity(0.14))
                    .foregroundStyle(.secondary)
                    .clipShape(Capsule())
            }

            UpdateControls(chinese: store.chinese)
                .padding(.top, 4)

            Text(store.s(
                "管理本机 AI Agent 的全部 Skill。一处编辑，多端软链同步。",
                "Manage all your local AI agent skills. Edit once, symlink everywhere."
            ))
            .foregroundStyle(.secondary)
            .multilineTextAlignment(.center)
            .frame(maxWidth: 340)
            .padding(.top, 4)

            RisingLines(paragraphs: store.chinese ? chineseMeaning : englishMeaning)
                .frame(maxWidth: 390)
                .padding(.top, 14)

            HStack(spacing: 14) {
                Link(store.s("网站主页", "Website"), destination: URL(string: "https://uecstudio.com/skillhub/")!)
                Text("·")
                    .foregroundStyle(.tertiary)
                Link("GitHub", destination: URL(string: "https://github.com/xujingbao/SkillHub")!)
            }
            .font(.callout)
            .padding(.top, 10)

            Text("© 2026 UEC Studio")
                .font(.callout)
                .foregroundStyle(.secondary)
                .padding(.top, 6)

            Spacer(minLength: 0)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .padding(28)
    }

    private var chineseMeaning: [String] {
        [
            "手里的 AI 工具越来越多：终端一个，编辑器一个，桌面又一个。每家的 Skill 各放各的目录，改了一处，另一处就旧了。",
            "SkillHub 只做这一件事：把散在各处的 Skill 收进同一座本地库，再用软链接挂到你要用的地方。一处写好，处处同步。",
            "文件始终留在你自己的硬盘上，不上传，也不绑账号。代码开源，干干净净，打开就能管。",
        ]
    }

    private var englishMeaning: [String] {
        [
            "AI tools keep multiplying: one in the terminal, one in the editor, another on the desktop. Each keeps skills in its own folder. Update one, and the rest fall behind.",
            "SkillHub does only this one thing: gather scattered skills into one local library, and link them wherever you work. Write once, stay in sync everywhere.",
            "Every file stays on your own disk — no cloud, and no account. Open source, plain files, ready whenever you open it.",
        ]
    }

    private var appIcon: NSImage {
        if let iconName = Bundle.main.object(forInfoDictionaryKey: "CFBundleIconFile") as? String,
           let url = Bundle.main.url(forResource: iconName, withExtension: "icns"),
           let image = NSImage(contentsOf: url) {
            return image
        }
        return NSApp.applicationIconImage
    }

    private var appVersion: String {
        Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "0.1.0"
    }

    private func chooseCanonicalFolder() {
        let panel = NSOpenPanel()
        panel.canChooseDirectories = true
        panel.canChooseFiles = false
        panel.canCreateDirectories = true
        panel.allowsMultipleSelection = false
        panel.prompt = store.s("设为统一库", "Select Library Folder")
        if panel.runModal() == .OK, let url = panel.url {
            store.setCanonicalDirectory(url)
        }
    }
}
