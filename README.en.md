# Instinct

[中文](README.md) · **English**　|　[Download](https://github.com/leipengo/Instinct/releases/tag/v0.9.0) · [Examples](docs/examples.md#english) · [Contribute](CONTRIBUTING.md#english)

**Instinct is an open-source desktop AI companion developed by Bravo Lei.** When you keep switching between a browser and a notes app, your AI client can suggest a reusable note template. One small card tells you what it would do. Approve that task once or dismiss it and keep working.

![A WorkBuddy card on macOS offers to prepare a web notes template. The buttons are Dismiss and Approve once.](docs/images/instinct-en.jpg)

*This macOS test card uses simulated activity. The current app UI is in Simplified Chinese.*

## Get started

Try **[Instinct Lite](https://github.com/leipengo/Instinct/releases/download/v0.9.0/Instinct-Lite.html)** first. Download the HTML file and open it in your browser. Click **换个例子** to cycle through four offline examples. Pick a client in the top right. Lite never observes your computer. Choose a desktop build for proactive reminders.

| What you want | Download | Getting started |
| --- | --- | --- |
| A Mac menu bar companion | [macOS DMG](https://github.com/leipengo/Instinct/releases/download/v0.9.0/Instinct-macOS.dmg) | Apple silicon, macOS 13+. Open the image and drag Instinct into Applications. |
| A Windows tray companion | [Windows x64 ZIP](https://github.com/leipengo/Instinct/releases/download/v0.9.0/Instinct-Windows-x64.zip) | Windows 10/11, .NET Framework 4.8 and WebView2. Extract the whole folder, then open `Instinct.exe`. |
| In-chat help in WorkBuddy | [WorkBuddy skill](https://github.com/leipengo/Instinct/releases/download/v0.9.0/Instinct-WorkBuddy.zip) | Upload the ZIP as-is through 专家·技能·连接器 → 技能 → 添加技能 → 上传技能. |
| A way to open Instinct from your AI client | [Multi-client plugin](https://github.com/leipengo/Instinct/releases/download/v0.9.0/Instinct-Plugin.zip) | Extract the folder. Follow the [plugin instructions](plugin/README.md#english). Helper scripts require Node.js 20+. |

> **v0.9.0 preview**　The Mac app is ad hoc signed and has no Apple notarization. It failed a local Gatekeeper assessment. The Windows build is unsigned and awaits testing on a real Windows machine. Keep OS protections enabled. Try Lite or [build from source](docs/build.md) if blocked. [Checksums](https://github.com/leipengo/Instinct/releases/download/v0.9.0/SHA256SUMS.txt) · [Test coverage](docs/verification.md#english)

## What one click can do

| What you’re doing | What Instinct might suggest | Result after approval |
| --- | --- | --- |
| Switching between a website and your notes | Prepare a reading template | A document with blank fields for source, key points and comments |
| Comparing two documents | Place two windows side by side | A local layout change for two eligible windows, with five minutes to undo it |
| Turning a discussion into action items | Make a checklist | A template with fields for task, owner and due date |
| Rewriting similar emails | Draft a reusable reply | A draft with blanks for the name and date. You fill it in and send it. |

These are examples. The desktop companion cannot see the contents of pages, messages or emails. It cannot fill in facts it has never seen. Ordinary browsing or weak evidence should lead to silence. [See sample results and a case where the model should wait →](docs/examples.md#english)

## How it works

1. **Choose your AI.** Open the desktop app, click **调整** (Adjust) and choose Codex, Claude Code, Qoder or WorkBuddy. You need a compatible, signed-in CLI for that client. No separate local model is required.
2. **Enable reminders.** Click **一键开启** (Enable). Instinct stays in the menu bar or system tray. Pause, stop or switch clients at any time. Switching clears recent observations. Instinct never silently changes providers. After quitting the app, enable it again to resume.
3. **Decide on one task.** Click **这次不用** (Dismiss) or let the card expire to skip it. **一键授权** (Approve once) applies to that specific action and client. The offer expires after 90 seconds. There’s no file picker or prompt to fill in.

| Client | Where desktop writing tasks open | What Lite does |
| --- | --- | --- |
| Codex | The session created for this task | Prefills a new conversation for you to send |
| Claude Code | The task session on supported desktop versions | Prefills a terminal prompt for you to confirm |
| Qoder | A new TXT file | Prefills a new conversation for you to send |
| WorkBuddy | A new TXT file written with WorkBuddy Code | **复制并打开** replaces your clipboard. Paste and send in WorkBuddy. |

If your client doesn’t open, choose **查看上次的文件** (Show last file) in the menu bar or tray. Text files live in the `Instinct` folder in your home directory. The WorkBuddy skill alone can handle chat requests. Proactive suggestions also require the desktop companion and a working WorkBuddy Code CLI. [Setup and switching](docs/guide.md#english)

## Privacy and cost

After you opt in, your chosen AI receives app names, switch order, counts and approximate active time. You can turn off optional signals for input activity, clipboard changes and window movement. Desktop observation collects no typed text, clipboard contents, window titles, screenshots, chat or file contents.

Local summaries reset every 15 minutes. Locking the screen, sleeping or being idle for about 90 seconds pauses observation. Instinct has no central activity dashboard. **App names alone can be sensitive.** Your client may connect to a service, consume quota and retain sessions. Enabling observation authorizes recurring model checks. Executing a suggestion requires separate approval. [Read about the data flow and limits](docs/privacy.md#english)

## Build Instinct with us

I’m **Bravo Lei**. I started Instinct because I wanted my AI to notice small repetitive chores early enough to help. I’d love to hear about a moment when you would welcome a suggestion or strongly prefer silence.

- [Share a scenario](https://github.com/leipengo/Instinct/issues/new?template=scenario.md) with fictional app names.
- [Report a bug](https://github.com/leipengo/Instinct/issues/new?template=bug.md). Windows and client handoff reports are especially useful.
- [Contribute code or docs](CONTRIBUTING.md#english). Help with an English UI, keyboard access, false-positive tests or another client adapter.

Created and developed by **Bravo Lei**. Copyright © 2026 Bravo Lei. [MIT License](LICENSE). Third-party components retain their own licenses.
