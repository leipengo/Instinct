# 安装、切换和接管

[English ↓](#english) · [下载 v0.9.0](https://github.com/leipengo/Instinct/releases/tag/v0.9.0) · [首页](../README.md)

### 想先看看

直接下载 [Instinct-Lite.html](https://github.com/leipengo/Instinct/releases/download/v0.9.0/Instinct-Lite.html)，用系统浏览器打开。右上角选客户端，下方换例子。看完按「这次不用」，可以再看一次。离线预览不需要登录。跳转到客户端时可能需要浏览器确认。

### 想主动收到提醒

1. 装好并登录至少一个兼容的 AI 命令行工具。是否能从图形客户端切回会话，还取决于版本、权限和系统注册的链接。
2. Apple 芯片 Mac 需要 macOS 13 以上。打开 [DMG](https://github.com/leipengo/Instinct/releases/download/v0.9.0/Instinct-macOS.dmg)，把 Instinct 拖入「应用程序」。Windows 10/11 x64 需要 .NET Framework 4.8 和 Microsoft Edge WebView2。将 [Windows ZIP](https://github.com/leipengo/Instinct/releases/download/v0.9.0/Instinct-Windows-x64.zip) 完整解压，打开里面的 `Instinct.exe`。Mac 包临时签名、未经公证，Windows 包未签名。若系统拦截，请保留安全设置，试用轻量版或[本地构建](build.md)。
3. 若旧版正在运行，先从菜单栏或托盘退出。打开 Instinct 后点「调整」，选一个 AI，检查要分享的活动范围，再点「好了 → 一键开启」。只打开程序不会开始观察。
4. 之后照常工作。有建议时点「一键授权」或「这次不用」。一次授权只对应这一张卡上的任务。文字生成期间可点「停止这次」。并排窗口后，5 分钟内可点「恢复窗口原位」。

### 哪个入口适合我

| 客户端 | 运行条件和跳转行为 |
| --- | --- |
| Codex | 需要兼容的 `codex`，可识别部分桌面包内置入口。文字任务结束后按会话编号打开对应对话 |
| Claude Code | 需要 `claude`。示例使用终端链接，可能需要先开启一次交互式会话。桌面接续需要 v2.1.285 或更新版本及账号支持 |
| Qoder | 需要兼容的 `qodercli` 或 `qoder`。生成文档后尝试用 Qoder 打开 |
| WorkBuddy | 桌面提醒使用 WorkBuddy Code。可识别 `codebuddy`、`cbc`、`codebuddy-code` 或兼容的内置入口。内置入口还需本机 Node.js。连接检查会发一个不含活动的 OK 请求，可能计费 |

### 单独使用 WorkBuddy

在办公版 WorkBuddy 中，点「专家·技能·连接器 → 技能 → 添加技能 → 上传技能」，直接导入 [Instinct-WorkBuddy.zip](https://github.com/leipengo/Instinct/releases/download/v0.9.0/Instinct-WorkBuddy.zip)。新开对话，试试「用 Instinct 帮我做一张两份资料的对照表」。聊天技能不会开始观察。后台提醒还需要桌面伴侣和可独立登录的 WorkBuddy Code。只登录办公版可能不够。

![WorkBuddy 设置与授权卡片，使用合成活动及模拟客户端](images/workbuddy.jpg)

轻量版的「复制并打开」会替换剪贴板。在 WorkBuddy 粘贴并发送。真实桌面提醒经本人同意后会直接生成一份文件，尝试由办公版打开。

### 切换、暂停与找回文件

<img src="images/switch.jpg" width="390" alt="暂停后切换 AI，切换时清除旧的活动记录">

在菜单栏或托盘打开卡片，点「切换」选择新的 AI。切换会清除旧的活动摘要，手动暂停会保留。连接失败时检查登录、兼容版本和系统权限。Instinct 不会自动把任务交给另一家 AI。

文字结果在 `~/Instinct` 或 `%USERPROFILE%\Instinct`。未能跳转时点「查看上次的文件」。客户端收到跳转请求后，Instinct 无法确认它最终显示了哪个页面。不会自动重发任务。点「暂停」可暂时停止，点「结束常驻」结束本次使用。退出不会删除成果。

## English

### Try the card

Download [Instinct Lite](https://github.com/leipengo/Instinct/releases/download/v0.9.0/Instinct-Lite.html) and open it in your system browser. Select a client in the upper right, then choose **换个例子** (Next example). The demo runs offline. Your browser may ask before opening a client. In the WorkBuddy demo, **复制并打开** replaces the clipboard. Paste and send the task yourself.

### Set up the desktop app

1. Install a supported AI CLI and sign in. The desktop client may require a separate login, a compatible version or a registered link handler.
2. On Apple silicon with macOS 13+, open the [DMG](https://github.com/leipengo/Instinct/releases/download/v0.9.0/Instinct-macOS.dmg) and drag Instinct into Applications. On Windows 10/11 x64, install .NET Framework 4.8 and Edge WebView2, extract the entire [Windows ZIP](https://github.com/leipengo/Instinct/releases/download/v0.9.0/Instinct-Windows-x64.zip) and run `Instinct.exe`. The Mac app lacks notarization and Windows lacks a publisher signature. If blocked, keep OS protections enabled and use Lite or a [local build](build.md).
3. Quit any older instance. Choose **调整** (Adjust), select a client, review the activity controls, then choose **好了** (Done) and **一键开启** (Enable). Opening the app alone never enables observation.
4. Choose **一键授权** (Approve once) or **这次不用** (Dismiss). **停止这次** stops an active writing task. For a window arrangement, use **恢复窗口原位** to restore the layout within five minutes.

### Client requirements

| Client | What you need |
| --- | --- |
| Codex | A compatible `codex` command, including some bundled desktop versions. Instinct uses the new session ID to request a return to that conversation. |
| Claude Code | A compatible `claude` command. For demo links, start an interactive session once to register the handler. Desktop resumption needs v2.1.285+ and account support. |
| Qoder | A supported `qodercli` or `qoder` command. Qoder opens the newly created text file. |
| WorkBuddy | WorkBuddy Code via `codebuddy`, `cbc`, `codebuddy-code` or a compatible bundled entry with Node.js. A connection probe requests an OK reply without activity data and may cost quota. |

For chat-only use, import [Instinct-WorkBuddy.zip](https://github.com/leipengo/Instinct/releases/download/v0.9.0/Instinct-WorkBuddy.zip) intact through **专家·技能·连接器 → 技能 → 添加技能 → 上传技能**. Ask for a comparison checklist. The skill does not start observation. The desktop app and a working WorkBuddy Code login are required for proactive reminders. The screenshots above use simulated activity.

### Control and recovery

Choose **切换** (Switch) from the menu bar or tray. Recent observations are cleared and a manual pause stays in effect. Check login, compatibility and permissions if a client fails. Instinct never silently falls back to a different AI.

Saved files live in `~/Instinct` or `%USERPROFILE%\Instinct`. Use **查看上次的文件** (Show last file) if handoff fails. Instinct cannot see what a client ultimately displayed and never resends a task automatically. Choose **暂停** (Pause) or **结束常驻** (Stop). Quitting preserves your saved work.

### 官方资料 · Official references

[Codex](https://developers.openai.com/codex/app/commands/) · [Claude Code links](https://code.claude.com/docs/en/deep-links) · [Claude desktop](https://code.claude.com/docs/en/desktop#coming-from-the-cli) · [Qoder](https://docs.qoder.com/user-guide/deeplink) · [WorkBuddy skills](https://www.workbuddy.cn/docs/workbuddy/From-Beginner-to-Expert-Guide/Function-Description/Skills-Market) · [WorkBuddy Code](https://www.codebuddy.cn/docs/cli/headless)
