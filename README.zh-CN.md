<div align="center">
<img src="Resources/AppIcon-1024.png" width="96" alt="Nabız 应用图标">

# Nabız

**把系统监控、开发工具和常用操作放进 Mac 菜单栏。**

看看什么拖慢了 Mac、哪个进程占用了端口、AI 用量还剩多少。也可以在同一个应用里录屏、签署 PDF 或打开笔记。

**免费开源 · macOS 14 及以上 · 支持 Apple 芯片和 Intel Mac**

[下载](../../releases/latest) · [安装](#安装) · [功能](#功能) · [隐私](#隐私) · [English](README.md) · [Türkçe](README.tr.md)

<img src="docs/hero.jpg" alt="Nabız 的系统面板、菜单栏、AI 对话和键盘启动器">
</div>

## 安装

从[最新版本](../../releases/latest)下载 DMG，将 Nabız 拖入“应用程序”文件夹。发布版本已签名并通过 Apple 公证。菜单栏面板会显示可用更新。

也可以使用 Homebrew 安装：

```bash
brew tap matakartal/nabiz https://github.com/matakartal/nabiz
brew trust matakartal/nabiz
brew install --cask matakartal/nabiz/nabiz
```

打开 Nabız 后，点击菜单栏图标。按 **⌃⌥Space** 打开启动器，输入 `:3000` 查找占用端口的进程，或输入 `5 km mi` 将公里换算成英里。快捷键可以在设置中修改。

## 功能

| 想做什么 | 在哪里操作 |
| --- | --- |
| 找出占用 CPU 或内存的应用 | **系统面板。** 实时查看 CPU、内存、GPU、网络、磁盘和电池，并查看高内存占用或闲置模拟器的处理建议。 |
| 查看正在运行的服务和项目 | **开发工具。** 按项目查找端口和开发服务器，查看 Git 分支和未推送的提交，清理前检查旧构建文件，并管理 Homebrew 更新。 |
| 查看 AI 限额和等待中的会话 | **AI 用量。** 跟踪 Claude、Codex 和 Gemini 的用量限额，查看正在等你授权的 Claude Code 会话、Token 用量和估算的 API 费用。 |
| 找到应用、文件或复制过的内容 | **启动器和剪贴板。** 打开应用、文件和快捷指令，换算单位、格式化 JSON、比较复制的文本，或从剪贴板历史找回内容。 |
| 录制或演示一个操作 | **截图和录屏。** 给截图加箭头、步骤编号或模糊效果。录制窗口或区域时可以加入音频和摄像头画面，编辑时添加点击缩放或字幕，再导出 MP4 或 GIF。 |
| 编辑 PDF、图片或视频 | **访达 → 服务 → 使用 Nabız 编辑。** 编辑和签署 PDF，让扫描件可以搜索，转换或缩放图片，裁剪视频，或者预览并撤销批量重命名。 |
| 安排一天的工作和生活 | **Komuta。** 在同一个窗口查看日历、Markdown 笔记、待办、公司记录、习惯和阅读计划。点击面板中的四方格按钮打开。 |

面板还提供天气、汇率和可选的 Hyperliquid 只读持仓。番茄钟、窗口布局、保持唤醒、浮动笔记和屏幕文字识别等工具，可从面板里的功能帮助入口查看。

| 启动器 | 截图编辑器 |
| --- | --- |
| ![显示开发工具的启动器](docs/launcher-dev.png) | ![带标注工具的截图编辑器](docs/screenshot-editor.png) |

## AI 对话

按 **⌃⌥I** 在 Komuta 中打开对话。如果 Mac 运行 macOS 26 或以上版本且已启用 Apple Intelligence，Apple 的设备端模型可以离线回答。也可以通过现有的命令行工具及账户选择 Claude、Codex、Grok 或 Gemini。Claude、Codex 和 Grok 可以联网搜索并附上来源。

在 Claude 或 Codex 对话中打开 **Nabız** 开关，可让所选服务商以只读方式访问相关笔记、日历事件或项目状态。对话支持附件、搜索、文件夹和置顶。

## Claude Code 与 Cursor

在 **设置 → MCP** 中启用连接。Claude Code、Claude Desktop 和 Cursor 可以查看本机端口、已运行的开发服务器和项目状态。[Claude Code 手动配置和状态栏设置](README.md#claude-code-and-cursor)。

## 快捷键

| 按键 | 操作 | 按键 | 操作 |
| --- | --- | --- | --- |
| ⌃⌥Space | 启动器 | ⌃⌥V | 剪贴板历史 |
| ⌃⌥S | 截图 | ⌃⌥R | 录屏 |
| ⌃⌥I | AI 对话 | ⌃⌥A | 快速提问 |
| ⌃⌥M | 浮动笔记 | ⌃⌥D | 听写 |

## 隐私

系统监测和文件处理都在 Mac 上完成。Nabız 不收集分析数据，也不要求注册账户。剪贴板历史和 AI 对话使用存放在钥匙串中的密钥加密。只有当前 macOS 用户可以访问本地 MCP 套接字。崩溃报告会留在本机，直到你主动发送。

检查更新和下载阅读资料时会连接 GitHub。天气功能将所选城市的坐标发送给 Open-Meteo，汇率来自 Frankfurter。Hyperliquid 使用你输入的公开地址查询只读持仓。已启用的 AI 服务会收到用量查询、云端对话消息以及你选择共享的上下文。Homebrew、网页搜索、测速和媒体下载在相应功能运行时联网。

使用录屏、辅助功能、麦克风、语音、日历或系统事件等功能时，macOS 可能会请求权限。Nabız 无需管理员权限即可运行。

## 构建和贡献

使用 Xcode 27 或更高版本（Swift 6.4）。运行 `./build.sh` 构建应用，运行 `swift test` 执行测试。

- [更新日志](CHANGELOG.md)列出各版本的改动。
- [获取帮助](SUPPORT.md)说明如何提问、报告错误和建议功能。
- [贡献指南](CONTRIBUTING.md)和[设计规范](docs/DESIGN.md)介绍项目的开发方式。
- [安全策略](SECURITY.md)说明如何私下报告安全问题。

Nabız 由 [Mehmet Ata Kartal](https://x.com/mehmetatakartal) 开发，源代码采用 [GNU GPL v3 或更高版本](LICENSE)。Nabız 名称和图标的使用规则见[商标指南](TRADEMARK.md)。

你也可以通过作者的 [Bybit 推荐链接](https://www.bybit.com/register?affiliate_id=971&group_id=971&group_type=1) 支持开发。

© 2026 Mehmet Ata Kartal.
