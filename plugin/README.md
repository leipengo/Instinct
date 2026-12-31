# Instinct 插件

由 **Bravo Lei** 开发 · Developed by **Bravo Lei** · Copyright © 2026 Bravo Lei · MIT

如果只想收到主动提醒，直接打开桌面伴侣即可。这个插件让你在已使用的 AI 里说「打开 Instinct」或「看看我能用哪个 AI」。它自己不会启动观察，也不能代你授权。

## 试一试

- 「打开 Instinct。」在卡片上查看范围，点「一键开启」。不用挑应用或文件。要换 AI，开启前点「调整」，开启后点「切换」。
- 「我在浏览器和笔记里来回切换，一边看网页一边记重点，能帮我做什么？」AI 会按当前对话给出一条建议。
- 如果你在对话里主动指明了几份笔记并要求整理，它还能用当前 AI 去重分组，另存带出处的新表或文档。这项操作会把指定的文字交给当前 AI。平常的桌面提醒不需要文件。

## 装到你正在用的 AI 里

解压后保留整个 Instinct-Plugin 文件夹，包括隐藏目录。先安装 Node.js 20 或更高版本，在这个文件夹打开终端，只运行自己使用的那一组。

### Codex

    codex plugin marketplace add .
    codex plugin add instinct@instinct-desktop

重新打开会话。移除时运行下列命令。

    codex plugin remove instinct@instinct-desktop
    codex plugin marketplace remove instinct-desktop

### Claude Code

    claude --plugin-dir .

插件只在这次打开的会话中启用。结束会话后不再加载。

### Qoder CLI

    qodercli plugin install .

移除时运行 qodercli plugin uninstall instinct。

### WorkBuddy

使用办公版时，在「专家·技能·连接器」里打开「技能」，点「添加技能 → 上传技能」，导入单独提供的 Instinct-WorkBuddy.zip。试着说「我一直在来回比对资料，帮我做一张对照清单」。这条任务直接在 WorkBuddy 对话里完成。

要在桌面收到主动提醒，另装 Instinct 桌面伴侣，在本机说「打开 Instinct」，也可以直接打开应用。WorkBuddy 的云端环境无法打开本机应用。全天判断需要能独立登录的 WorkBuddy Code。桌面卡片中的「一键授权」只处理提示的那一件事。

使用命令行的同事可在完整的 Instinct-Plugin 目录中运行以下命令，当前会话结束后失效。

    codebuddy --plugin-dir .

如需检查插件格式，可运行 codebuddy plugin validate . 。

## 桌面伴侣放在哪儿

- Mac 放到「应用程序」或个人「应用程序」。需要 0.9.0 的 Instinct.app，且应用通过结构签名检查。
- Windows 把完整的 Instinct 目录放到 %LOCALAPPDATA%\Programs 或你的 Applications 文件夹。插件会检查程序和三个配套组件是否与这一版相同。
- 位置不对、版本不同或系统阻止时，插件不会替你绕过限制。安装插件不会授予系统权限，也不会替你登录。桌面版仍需至少一个已安装并登录的兼容 AI 命令行工具。

---

## English

**Instinct was developed by Bravo Lei.** Copyright © 2026 Bravo Lei. Released under the MIT License.

The optional plugin lets your AI client check for installed clients, show the desktop companion, suggest a shortcut based on what you describe or organize notes you explicitly name. Only the desktop app can offer background reminders. Enabling the plugin does not start observation or approve tasks.

Extract the entire Instinct-Plugin folder, including hidden directories. With Node.js 20+ installed, open a terminal there and choose your client.

| Client | Start | Remove |
| --- | --- | --- |
| Codex | Run the two commands in the Codex section above, then open a new session. | Run the two removal commands in that section. |
| Claude Code | claude --plugin-dir . | Close this session. |
| Qoder CLI | qodercli plugin install . | qodercli plugin uninstall instinct |
| WorkBuddy Code | codebuddy --plugin-dir . | Close this session. |

For the WorkBuddy desktop skill, import the separate Instinct-WorkBuddy.zip without extracting it. Choose 专家·技能·连接器 → 技能 → 添加技能 → 上传技能. Ask for a reusable email draft with the name and date left blank. This works as a chat request. Cloud sessions cannot launch an app on your computer.

To open the companion from a local session, put Instinct.app in /Applications or ~/Applications on macOS. On Windows, put the extracted Instinct directory inside %LOCALAPPDATA%\Programs or your Applications folder. Use the desktop build from the same release. The helper checks the app version and signature structure on macOS or the executable and three library digests on Windows. The macOS check does not establish publisher identity.

The notes skill processes only files you explicitly select in chat. Their text is shared with that client. It creates a new TXT or XLSX file with references to the original lines. This is separate from background reminders.
