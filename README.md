# SkillHub

管理本机 AI Agent 的全部 Skill。一处编辑，多端软链同步。

需要 macOS 14 或更高版本（Apple Silicon）。原生 SwiftUI 构建，无第三方依赖。

## 安装

从 [uecstudio.com/skillhub](https://uecstudio.com/skillhub/) 下载 `SkillHub-0.3.0-macOS.zip`，解压后把 `SkillHub.app` 放进「应用程序」。

第一次打开若被系统拦住，先尝试打开一次，再到「系统设置 → 隐私与安全性」里点「仍要打开」；或在访达里按住 Control 点 `SkillHub.app`，再选「打开」。

## 功能

- **15 款 AI Agent 自动检测与官方品牌图标**：自动探测本机 `/Applications`、CLI 可执行文件与配置目录，支持 **Antigravity、Cursor、Claude Code、Codex、Gemini CLI、OpenCode、DeepSeek Harness、WorkBuddy、WorkBuddy AI、Pi、TRAE、Windsurf、GitHub Copilot、Cline、Goose**。
- **统一本地库与实时监听**：以 `~/.agents_skills/` 为单一源目录（可在设置中更改），自动监听外部文件变更并实时同步刷新。
- **散落 Skill 批量归集与冲突处理**：支持一键「全部归集」散落 Skill；自动识别同名独立副本与失效软链接，提供 `SKILL.md` 对比、保留统一库/覆盖/重命名及一键修复全部断链。
- **多端软链与批量操作**：支持侧边栏多选 Skill 批量启用/停用链接或移至废纸篓，支持按状态筛选（全部 / 已链接 / 未链接 / 待归集 / 冲突）与全文检索。
- **GitHub / ZIP 导入与打包导出**：支持从 GitHub 仓库/子目录、`.zip` 压缩包或本地目录一键导入 Skill，也支持导出为 `.zip` 或复制安装命令。
- **Markdown 预览、校验与目录树编辑**：支持 `SKILL.md` frontmatter 校验、未保存切换提醒、新建模板（含 `scripts/`、`references/`、`templates/`）以及目录树内新建、重命名、删除附属文件。
- **双语与主题切换**：支持跟随系统、中文、English，以及跟随系统、亮色、暗色主题。

## 构建与测试

仓库不依赖外部包管理器，在装有 Swift 工具链的 macOS 上直接执行：

```bash
swift test
./build.sh
```

构建产物位于 `build/SkillHub.app` 与 `build/SkillHub-0.3.0-macOS.zip`。

## 致谢与开源许可

- 应用源码：[MIT License](LICENSE) · © 2026 [UEC Studio](https://uecstudio.com)
- 品牌图标取自 [Lobe Icons](https://github.com/lobehub/lobe-icons)（MIT License），商标归各自所有者所有。
