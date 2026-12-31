# 一起开发 Instinct

[English ↓](#english) · [首页](README.md) · [构建与测试](docs/build.md)

欢迎你来。我们最想听到一个具体的瞬间，比如「我已经来回切了好几次窗口，希望它问我要不要并排」或「我只是翻了两页，请安静」。

## 先选一件小事

| 方向 | 从哪里开始 | 做到什么算完成 |
| --- | --- | --- |
| 减少误提醒 | [分享场景](https://github.com/leipengo/Instinct/issues/new?template=scenario.md) · [模型提示](tools/clients.json) | 给出一对相似的虚构场景，一个值得建议，一个该保持安静。写明取舍依据 |
| 英文界面和无障碍 | [卡片](web/index.html) · [布局](web/glass.css) | 先覆盖一个完整流程。用键盘操作，并检查 320 像素宽度、明暗两种外观 |
| Windows 真机体验 | [安装指南](docs/guide.md) · [问题模板](https://github.com/leipengo/Instinct/issues/new?template=bug.md) | 记录版本、能否启动、暂停、恢复和退出，说明哪些步骤被系统拦截 |
| 接入新的 AI 客户端 | [Mac](mac/Client.swift) · [Windows](windows/Client.cs) · [参数](tools/clients.json) | 同时覆盖未登录、取消、迟到回复和跳转失败。只允许固定入口及参数 |

## 提交改动

1. Fork 仓库，从 `main` 新建分支。大的改动建议先在 [Issues](https://github.com/leipengo/Instinct/issues) 讨论。
2. 每次解决一个问题。为行为变化补一条可重复的测试，先运行下面的命令，再按[构建指南](docs/build.md)检查受影响的平台。
3. 发起 Pull Request，说明原来的行为、改后的行为、实测平台和没测到的部分。界面变化请用模拟内容附图。

```sh
node --test tests/core.test.cjs tests/plugin.test.cjs
python3 tools/render.py lite dist/Instinct-Lite.html
```

请保留本人开启、单次授权、随时暂停和拒绝过期任务的行为。只使用模拟数据。公开讨论里请删去账号、路径、私聊、访问凭据和可识别他人的截图。提交贡献时请确认你有权按 [MIT 许可](LICENSE)分享这些改动。

## English

Welcome! A short example of a helpful suggestion or a bad interruption can be as useful as code. [Share a scenario](https://github.com/leipengo/Instinct/issues/new?template=scenario.md) or [report a bug](https://github.com/leipengo/Instinct/issues/new?template=bug.md) using invented details.

| Area | Good first contribution |
| --- | --- |
| Fewer interruptions | Give two similar synthetic cases, one worth a suggestion and one where the model should wait. Explain the difference in evidence. See [client prompts](tools/clients.json). |
| English UI and accessibility | Translate one complete [card flow](web/index.html). Test keyboard navigation and a 320 px viewport in light and dark modes. |
| Windows testing | Follow the [setup guide](docs/guide.md#english). Report OS and client versions, startup, pause, resume and exit. Record any OS blocks. |
| Client support | Cover login failure, cancellation, stale replies and failed handoffs on [macOS](mac/Client.swift) and [Windows](windows/Client.cs). Keep executable names and arguments fixed. |

Fork the repository and branch from `main`. For a bigger feature, start with an [issue](https://github.com/leipengo/Instinct/issues). Keep each pull request focused. Run the commands above and the relevant [platform tests](docs/build.md). Describe the previous and new behavior, the exact environments tested and what remains unverified. Attach synthetic screenshots for UI changes.

Preserve opt-in observation, one-time approval, pause controls and rejection of expired tasks. Keep accounts, paths, chat logs, credentials and identifiable screenshots out of public reports. Only contribute work you can share under the [MIT License](LICENSE).
