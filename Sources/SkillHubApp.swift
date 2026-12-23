import SwiftUI
import AppKit

@main
struct SkillHubApp: App {
    @StateObject private var store = SkillStore()
    @Environment(\.openWindow) private var openWindow

    var body: some Scene {
        WindowGroup("SkillHub") {
            ContentView()
                .environmentObject(store)
                .frame(minWidth: 960, minHeight: 620)
                .preferredColorScheme(store.theme.colorScheme)
                .onAppear {
                    store.theme.apply()
                }
        }
        .windowStyle(.titleBar)
        .defaultSize(width: 1120, height: 720)
        .commands {
            CommandGroup(replacing: .appInfo) {
                Button(store.s("关于 SkillHub", "About SkillHub")) {
                    store.settingsTab = .about
                    openWindow(id: "skillhub-settings")
                    NSApp.activate(ignoringOtherApps: true)
                }
            }

            CommandGroup(replacing: .appSettings) {
                Button(store.s("设置…", "Settings…")) {
                    store.settingsTab = .general
                    openWindow(id: "skillhub-settings")
                    NSApp.activate(ignoringOtherApps: true)
                }
                .keyboardShortcut(",", modifiers: .command)
            }

            CommandGroup(replacing: .newItem) {
                Button(store.s("新建 Skill…", "New Skill…")) {
                    store.isShowingNewSkillSheet = true
                }
                .keyboardShortcut("n", modifiers: .command)

                Button(store.s("导入 Skill…", "Import Skill…")) {
                    store.isShowingImportSheet = true
                }
                .keyboardShortcut("i", modifiers: [.command, .shift])

                Button(store.s("添加项目目录…", "Add Project Folder…")) {
                    store.isShowingAddTargetSheet = true
                }
                .keyboardShortcut("n", modifiers: [.command, .shift])

                Divider()

                Button(store.s("刷新扫描", "Refresh")) {
                    store.refresh()
                }
                .keyboardShortcut("r", modifiers: .command)
            }
        }

        Window(store.s("SkillHub 设置", "SkillHub Settings"), id: "skillhub-settings") {
            SettingsWindowView()
                .environmentObject(store)
        }
        .windowResizability(.contentSize)
    }
}
