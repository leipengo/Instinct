# 构建与测试 · Build and test

[中文首页](../README.md) · [English home](../README.en.md) · [Contributing](../CONTRIBUTING.md)

从仓库根目录运行下面的命令。只构建你需要的版本。轻量版只需 Python 3.9+。桌面程序运行时无需 Python 或 PowerShell。

Run these commands from the repository root. Pick the targets you need. Only Python 3.9+ is required to build Lite. End users do not need Python or PowerShell to run the desktop apps.

### 代码位置 · Source map

| 目录 / Folder | 作用 / Purpose |
| --- | --- |
| [web](../web) | 共享卡片、客户端切换与轻量示例 / Shared reminder card, client selection and Lite examples |
| [mac](../mac) · [windows](../windows) | 本机活动摘要、授权、文件和窗口操作 / Native summaries, consent, documents and window placement |
| [tools/clients.json](../tools/clients.json) | 命令行参数和模型提示 / Fixed CLI options and model instructions |
| [plugin](../plugin) · [workbuddy](../workbuddy) | 通用插件与办公版技能 / Multi-client plugin and standalone WorkBuddy skill |
| [tests](../tests) | 合成事件、应用边界、包和客户端检查 / Synthetic events, native boundaries, packaging and client checks |

模型只能提出等待、写作或符合条件的双窗口并排。原生端验证本轮建议、目标、客户端和单次授权。模型无法指定命令、输出路径或窗口位置。整理指定文字的插件是独立入口。

The model can wait, propose writing or suggest an eligible window pair. The native host validates the current offer, target, client and one-use authorization. The model cannot select commands, output paths or window geometry. Organizing explicitly named notes is a separate plugin entry point.

### 轻量版 · Lite

```sh
python3 tools/render.py lite dist/Instinct-Lite.html
```

### macOS

Apple 芯片，macOS 13+，需要 Xcode 命令行工具。产物采用临时签名，不含发行证书或公证。

On Apple silicon with macOS 13+ and Xcode Command Line Tools, this builds an ad hoc signed DMG. No distribution certificate or notarization is included.

```sh
python3 tools/mac.py dist
```

### Windows x64

需要 Python 3.9+ 和带 Roslyn 的 PowerShell 7。脚本从 NuGet 获取固定版本的 .NET Framework 4.8 参考程序集和 WebView2，验证 SHA-256 后编译。Windows 包保留微软的 LICENSE.txt 和 NOTICE.txt，Instinct 的许可在 Instinct-LICENSE.txt。

Use Python 3.9+ and PowerShell 7 with Roslyn. The cross-build script downloads pinned .NET Framework 4.8 reference assemblies and WebView2 from NuGet and checks their SHA-256 hashes. The ZIP retains the Microsoft license and notice. Instinct’s license is in Instinct-LICENSE.txt.

```sh
python3 tools/windows.py dist build-cache pwsh
```

### 插件与技能 · Plugin and skill

先构建 Windows 版。`--sync` 会更新 `plugin/lib/win-release.json`，使两个插件的启动检查与实际 Windows 程序匹配。发布前只在干净工作区执行，并核对变更。

Build Windows first. `--sync` updates `plugin/lib/win-release.json` so both helpers verify the exact Windows executable and libraries. Run it in a clean checkout and review the digest changes.

```sh
python3 tools/plugin.py dist/Instinct-Windows-x64.zip dist/Instinct-Plugin.zip --sync
python3 tools/workbuddy.py dist/Instinct-Plugin.zip dist/Instinct-WorkBuddy.zip
```

### 基础测试 · Core checks

Node.js 20+，PowerShell 7 和 Apple Swift 分别运行对应测试。非 Windows 平台的 WindowsCore 测试使用模拟窗口和文件接口。

Use Node.js 20+, PowerShell 7 and Apple Swift for their respective checks. On other platforms, WindowsCore uses simulated window and file-handle interfaces.

```sh
node --test tests/core.test.cjs tests/plugin.test.cjs
pwsh -NoProfile -NonInteractive -File tests/WindowsCore.ps1
mkdir -p build proof
swiftc mac/Client.swift mac/Takeover.swift mac/Workbook.swift mac/Routing.swift mac/Resident.swift tests/ResidentTests.swift -o build/resident
build/resident
swiftc mac/Client.swift mac/Takeover.swift mac/Workbook.swift tests/TakeoverTests.swift -o build/takeover
build/takeover
```

### 界面 · UI

准备 Chrome 与 `playwright-core`。非默认位置请设置 `CHROME` 为可执行文件路径。以下测试在隔离浏览器里运行，拦截测试副本对客户端的跳转，不替你发送消息。

Install Chrome and make `playwright-core` available to Node. Set `CHROME` to the executable if needed. These tests use isolated browser contexts, intercept links in a test copy and send no messages.

```sh
mkdir -p build proof
npm install --no-save --no-package-lock --ignore-scripts playwright-core
python3 tools/render.py mac build/mac.html
python3 tools/render.py windows build/windows.html
node tests/renderer.cjs build proof
node tests/lite.cjs dist/Instinct-Lite.html proof
```

### 客户端 · Client checks

`verify_hosts.py` 使用临时目录检查 Codex 和 Claude Code，已安装 Qoder CLI 时也会检查。可通过 `QODER_SCRIPT` 指定 Qoder 官方脚本。第二行的路径请换成实际的 CodeBuddy 命令行 JS 入口。

The first test uses temporary homes for Codex and Claude Code and includes Qoder CLI when installed. Set `QODER_SCRIPT` for a local Qoder JS entry. Replace the last argument of the second command with the local CodeBuddy CLI JavaScript entry point.

```sh
python3 tests/verify_hosts.py
python3 tests/verify_buddy.py plugin dist/Instinct-WorkBuddy.zip /path/to/codebuddy
```

### Mac 集成测试 · Mac integration tests

测试包单独构建，只注入合成活动。每次用空输出目录。窗口测试只移动两个临时应用，需预先具有辅助功能权限。发行包不包含测试入口。

Build the test app separately. It receives synthetic activity. Use empty output directories for every run. The window test uses two temporary apps and needs existing Accessibility permission. Release builds exclude test entry points.

```sh
python3 tools/mac.py build --test-harness tests/BubbleHarness.swift
mkdir -p proof/guards proof/windows
build/Instinct.app/Contents/MacOS/Instinct proof/guards --guards
python3 tests/pair.py build/Instinct.app proof/windows
```

`--buddy` 和 `--switch` 检查模拟交接和切换。`--quiet --rollover` 跨过一次真实的 15 分钟边界。`--model` 和 `--codex-write` 会调用已登录的 Codex，可能消耗额度，后者还会产生真实会话。只在明确要做在线验证时选择。

`--buddy` and `--switch` check simulated handoff and switching. `--quiet --rollover` runs across a real 15-minute boundary. `--model` and `--codex-write` contact a signed-in Codex client and may use quota. The latter creates a real session. Use only for intentional online checks.
