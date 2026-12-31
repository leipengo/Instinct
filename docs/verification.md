# v0.9.0 验证范围

[English ↓](#english) · [安装](guide.md) · [自己构建与测试](build.md)

这是预览版。下面把本次发布包的检查和开发阶段的隔离测试分开列出。一个客户端能安装插件，不能证明它已登录或成功接管了真实工作。

### 本次发布包

| 项目 | 已检查 | 仍需验证 |
| --- | --- | --- |
| Mac | 只读挂载、签名结构、Apple 芯片架构、版本、版权和内嵌资源 | 发行签名和公证。本机 Gatekeeper 评估拒绝该临时签名包 |
| Windows | x64 构建、7 个文件、内嵌卡片、微软组件与原始许可、插件校验值、C# 核心和模拟事件 | 正式签名、真实 Windows 安装、托盘与客户端跳转 |
| 轻量版 | 离线加载、宽屏及 390 和 320 像素、明暗、四个示例、四个客户端地址和复制提示 | 测试副本拦截跳转和剪贴板写入，未替本人发送 |
| 通用插件 | 隔离环境检查 Codex、Claude Code、Qoder CLI 和 WorkBuddy Code 的识别与加载，核对助手文件、清理临时插件 | 已登录账号下的真实对话效果 |
| WorkBuddy 技能 | 根目录入口、许可和两份配套脚本。用独立与内置命令行检查插件清单 | 办公版界面导入、已登录生成和真实文件打开 |

### 开发阶段实测

- Mac 隔离测试使用合成事件真实运行 920 秒，跨过一次 15 分钟摘要清理。两端使用模拟时钟覆盖 24 小时，未连续实跑 24 小时。
- 一次真实 Codex 判断选择等待。另一次用预设建议触发真实写作，回读的会话内容与保存的文档相符。测试拦截前台跳转。其他三种客户端的真实登录后生成和跳转尚未验收。
- 两个临时测试应用实际完成并排和恢复。拒绝、取消、过期、切换客户端、迟到回复、重复授权和结果被修改均有对应测试。
- 截图只使用隔离窗口和合成活动。所有示例均为说明用途，实际建议由模型决定。

## English

This preview separates artifact checks from earlier isolated integration runs. Plugin installation alone says nothing about account login or a successful live handoff.

| Area | Checked for the release | Still unverified or blocked |
| --- | --- | --- |
| macOS | Read-only mount, signature structure, Apple silicon, version, copyright and embedded assets | Distribution signing and notarization. Gatekeeper rejected the ad hoc signed build locally. |
| Windows | x64 build, seven files, embedded card, Microsoft components and notices, launcher digests, C# core and simulated events | Publisher signature, real Windows installation, tray and handoffs |
| Lite | Offline loading, wide and 390/320 px layouts, both themes, four examples, client routes and copy notices | Tests intercepted navigation and clipboard writes in a copy. No message was sent. |
| Multi-client plugin | Isolated validation and loading for Codex, Claude Code, Qoder CLI and WorkBuddy Code, helper checks and cleanup | Live conversations with signed-in accounts |
| WorkBuddy skill | Root skill entry, license and two helpers. Standalone and bundled CLI plugin manifest checks | Desktop skill import and signed-in writing and file opening |

Earlier development checks used a 920-second macOS run with synthetic events across one 15-minute reset. Both platforms covered 24 hours with simulated clocks. There was no continuous 24-hour field run.

A live Codex decision chose to wait. A separate seeded suggestion triggered real Codex writing. The saved file matched the session reply. Tests intercepted the foreground handoff. Live signed-in generation and app switching in the other three clients still need testing.

Two disposable test applications really moved side by side and back. Other tests exercise dismissal, cancellation, expiration, client changes, late responses, replay and modified output. Screenshots use isolated test windows and synthetic activity. Example outputs illustrate the intended experience.
