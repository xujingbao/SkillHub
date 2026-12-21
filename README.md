# SkillHub

管理本机 AI Agent 的全部 Skill。一处编辑，多端软链同步。

需要 macOS 14 或更高版本（Apple Silicon）。原生 SwiftUI 构建，无第三方依赖。

## 安装

从 [uecstudio.com/skillhub](https://uecstudio.com/skillhub/) 下载 `SkillHub-0.2.0-macOS.zip`，解压后把 `SkillHub.app` 放进「应用程序」。

第一次打开若被系统拦住，先尝试打开一次，再到「系统设置 → 隐私与安全性」里点「仍要打开」；或在访达里按住 Control 点 `SkillHub.app`，再选「打开」。

## 功能

- **15 款 AI Agent 自动检测与官方品牌图标**：自动探测本机 `/Applications`、CLI 可执行文件与配置目录，支持 **Antigravity、Cursor、Claude Code、Codex、Gemini CLI、OpenCode、DeepSeek Harness、WorkBuddy、WorkBuddy AI、Pi、TRAE、Windsurf、GitHub Copilot、Cline、Goose**。
- **统一本地库**：以 `~/.agents_skills/` 为单一源目录（可在设置中更改），所有 `SKILL.md` 及附属模板、脚本只存一份真实文件。
- **散落 Skill 一键归集**：自动扫描各已安装 Agent 目录中的独立 Skill，标注来源品牌，一键移入统一库并在原路径保留软链接。
- **多端与项目级软链开关**：默认仅展示本机已检测到的 Agent，也可一键展开全部；同时支持添加任意项目的 `.cursor/skills`、`.claude/skills` 等目录并自动匹配品牌图标。
- **Markdown 预览与完整目录树浏览**：支持 `SKILL.md` 的结构化预览（YAML 元数据卡片、标题层级、表格、提示块、一键复制代码块）、分栏实时预览与直接编辑（`⌘S`）；带子目录的 Skill 自动展开目录树，可直接查看与编辑 `scripts/`、`templates/`、`references/` 下的代码、配置与图片。
- **双语与主题切换**：支持跟随系统、中文、English，以及跟随系统、亮色、暗色主题。

## 构建

仓库不依赖 Xcode 工程或外部包管理器，在装有 Swift 工具链的 macOS 上直接执行：

```bash
./build.sh
```

构建产物位于 `build/SkillHub.app` 与 `build/SkillHub-0.2.0-macOS.zip`。

## 致谢与开源许可

- 应用源码：[MIT License](LICENSE) · © 2026 [UEC Studio](https://uecstudio.com)
- 品牌图标取自 [Lobe Icons](https://github.com/lobehub/lobe-icons)（MIT License），商标归各自所有者所有。
