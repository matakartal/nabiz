<div align="center">

<img src="Resources/AppIcon-1024.png" width="112" alt="Nabız 图标">

# Nabız

**免费的开源 macOS 菜单栏应用，集系统监视和开发工具于一身。**

查看哪些应用占用系统资源、查找端口对应的进程，并跟踪 Claude、Codex 或 Gemini 的用量限额。
还内置启动器、剪贴板历史、截图标注和屏幕录制。

<a href="../../releases/latest"><img src="https://img.shields.io/badge/%E5%85%8D%E8%B4%B9%E4%B8%8B%E8%BD%BD-Nab%C4%B1z-1DB954?style=for-the-badge&logo=apple&logoColor=white" alt="下载 Nabız"></a>

[English](README.md) · [Türkçe](README.tr.md)

<br>

<img src="docs/hero.jpg" alt="Nabız：菜单栏、面板、AI 对话窗口和启动器">

</div>

## 一分钟上手

1. [下载最新 DMG](../../releases/latest)，或[通过 Homebrew 安装](#安装)。支持 macOS 14 及以上的 Apple 芯片和 Intel Mac。
2. 点击菜单栏里的 Nabız 图标，查看 CPU、内存、电池和处理建议。
3. 按 **⌃⌥Space** 打开启动器并输入 `:3000`，查看哪个进程占用该端口。按 **⌃⌥S** 截图并添加标注。

## 功能

- **面板：** 菜单栏显示 CPU、内存、GPU、网络、磁盘、电池、AI 用量限额、行情或汇率。内存不足时告诉你原因，并一键执行
  释放最多内存的那一步。还有历史记录、外接显示器亮度、日历、天气（无需定位权限）、Hyperliquid 行情和汇率，以及通过公开地址只读查看的
  Hyperliquid 持仓（接近强平时提醒）。顶部第四个仪表显示某个行情的 24 小时走势（默认 BTC）。
- **Komuta：** 从面板的四方格按钮、菜单栏图标的右键菜单、启动器中输入 "komuta" 或 Dock 图标打开，也可每天早上自动打开。
  概览用几句话总结今天，提供快捷工具和一键处理的“待你处理”；公司与产品（事项、会议与决定、证件、税号和 IBAN）、
  Markdown 笔记与待办（用文字写日期和优先级，并提醒）、日历、健康（习惯、屏幕时间、睡眠、喝水、体重）与周报，
  以及按每日计划阅读《古兰经》、《旧约》和《新约》：记住读到的经文，可用四种颜色标记、划线、加书签和笔记，并在页面旁与 AI 讨论。
- **AI 对话（⌃⌥I，在 Komuta 中）：** 默认使用 Apple 设备端模型——免费、无需账号、数据不离开 Mac、离线可用（Apple Intelligence，
  macOS 26）。也可切换到 Claude、Codex、Grok 或 Gemini；Claude、Codex 和 Grok 可以联网搜索并附上来源。模型旁的 **Nabız**
  按钮打开时，Claude 和 Codex 可以只读地查看你在 Nabız 中的公司、笔记、日历和这台 Mac；关闭时就像普通 AI 一样回答。
- **为 AI 时代的开发者而做：** 查看并一键停止被遗忘的开发服务器，输入 `:3000` 查看谁占用了端口；Claude Code 和
  Cursor 可以通过 **MCP**（模型上下文协议）读取这些信息，复用已在运行的服务器。在用完之前看到 Claude、Codex、Gemini 的用量限额，也可显示在 Claude Code 的状态栏里（设置 → AI 限额 → 复制设置，粘贴到 `~/.claude/settings.json`）；一个账号快用完时，一键用另一个账号打开新的 CLI 会话。
  列出所有正在运行的 Claude Code 会话，等待授权的排在最前，并可发送通知；还能看到今天和本周用了多少 token、按 API 价格折合多少钱（按会话、项目和模型）。
  清理 AI 智能体（agent）用完的 Git worktree、构建目录、闲置的 `node_modules` 和多余的模拟器——列出大小，询问后才删除。
- **截图（⌃⌥S）与录屏（⌃⌥R）：** 箭头、方框、文字、步骤编号、模糊和边框；录屏会平滑指针并在点击处放大，可导出
  4K MP4 或 GIF。
- **启动器（⌃⌥Space）：** 应用、文件、命令、计算与换算、剪贴板历史（⌃⌥V）、代码片段、可为任意一项设置自己的快捷键或别名。
- **日常工具：** 番茄钟与专注模式、保持唤醒、计时器、浮动笔记（⌃⌥M）、窗口布局、取色、屏幕文字识别、网速测试等。

## 安装

```bash
brew tap matakartal/nabiz https://github.com/matakartal/nabiz && brew trust matakartal/nabiz && brew install --cask matakartal/nabiz/nabiz
```

或从 [Releases](../../releases/latest) 下载 `Nabiz-x.y.z.dmg`，拖入“应用程序”文件夹。已签名并经 Apple 公证，
支持 Apple 芯片和 Intel，需要 macOS 14 或更高版本。界面目前提供英语和土耳其语。

## 隐私

所有关于你 Mac 的数据都在本机测量，没有统计分析，也不需要账号。只有汇率、行情、天气（仅城市坐标）、更新检查、
你开启的 AI 服务商（打开对话中的 **Nabız** 按钮时，也会发送 Nabız 只读工具读取到的内容），以及你主动发起的操作（网页搜索、视频下载、网速测试）才会联网。

## 许可

[GNU GPL v3 或更高版本](LICENSE)。名称和图标不在许可范围内，派生版本请使用自己的名称（见
[TRADEMARK.md](TRADEMARK.md)）。© 2026 Mehmet Ata Kartal · [X 上关注 @mehmetatakartal](https://x.com/mehmetatakartal)
