# SkillHub

管理本机 AI Agent 的全部 Skill。一处编辑，多端软链同步。

需要 macOS 14 或更高版本（Apple Silicon）。原生 SwiftUI 构建，无第三方依赖。

## 安装

从 [uecstudio.com/skillhub](https://uecstudio.com/skillhub/) 下载 `SkillHub-0.1.0-macOS.zip`，解压后把 `SkillHub.app` 放进「应用程序」。

第一次打开若被系统拦住，先尝试打开一次，再到「系统设置 → 隐私与安全性」里点「仍要打开」；或在访达里按住 Control 点 `SkillHub.app`，再选「打开」。

## 功能

- **统一本地库**：以 `~/.agents_skills/` 为单一源目录（可在设置中更改），所有 `SKILL.md` 及附属模板、脚本只存一份真实文件。
- **散落 Skill 一键归集**：自动扫描各工具目录中的独立 Skill，一键移入统一库并在原路径保留软链接。
- **多端软链接开关**：内置支持 Antigravity（`~/.gemini/config/skills`）、Cursor（`~/.cursor/skills`）、Claude Code（`~/.claude/skills`）、Codex（`~/.codex/skills`），并可添加任意项目的 `.cursor/skills` 或 `.claude/skills` 目录按项目独立启停。
- **内置编辑器**：解析 YAML Frontmatter，支持搜索、直接编辑保存 `SKILL.md`（`⌘S`）、查看附属文件、在访达显示或调用外部编辑器打开。
- **中英双语与主题切换**：支持跟随系统、中文、English，以及跟随系统、亮色、暗色主题。

## 构建

仓库不依赖 Xcode 工程或外部包管理器，在装有 Swift 工具链的 macOS 上直接执行：

```bash
./build.sh
```

构建产物位于 `build/SkillHub.app` 与 `build/SkillHub-0.1.0-macOS.zip`。

## 开源许可

[MIT License](LICENSE) · © 2026 [UEC Studio](https://uecstudio.com)
