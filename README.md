# Instinct

**中文** · [English](README.en.md)　|　[下载](https://github.com/leipengo/Instinct/releases/tag/v0.9.0) · [使用示例](docs/examples.md) · [一起开发](CONTRIBUTING.md)

**Instinct 是由 Bravo Lei 开发的开源桌面 AI 伴侣。** 当你反复在网页和笔记之间切换，它会让你选好的 AI 判断有没有能帮上忙的地方。有合适的建议才弹出一张卡片。你看完，点一次「一键授权」，它就去做卡片上写的那件事。

![Instinct 的 Mac 测试卡片，WorkBuddy 建议帮你做一份网页笔记模板，可选这次不用或一键授权](docs/images/instinct-zh.jpg)

*图中使用模拟活动演示 Mac 版。当前界面为简体中文。*<br>
*An open-source desktop companion by Bravo Lei. [Read the English guide →](README.en.md)*

## 从这里开始

先试 **[轻量版](https://github.com/leipengo/Instinct/releases/download/v0.9.0/Instinct-Lite.html)**。下载后用系统浏览器打开，点「换个例子」，右上角可以换 AI。四个例子都能离线预览，不会观察电脑。想在平时工作时收到提醒，再装桌面版。

| 你想做什么 | 选这个 | 打开方式 |
| --- | --- | --- |
| 在 Mac 菜单栏常驻 | [下载 Mac 版](https://github.com/leipengo/Instinct/releases/download/v0.9.0/Instinct-macOS.dmg) | Apple 芯片，macOS 13 或更新。打开 DMG，拖入「应用程序」 |
| 在 Windows 托盘常驻 | [下载 Windows x64 版](https://github.com/leipengo/Instinct/releases/download/v0.9.0/Instinct-Windows-x64.zip) | Windows 10/11，需 .NET Framework 4.8 和 WebView2。完整解压后打开 `Instinct.exe` |
| 在 WorkBuddy 对话里直接使用 | [下载 WorkBuddy 技能](https://github.com/leipengo/Instinct/releases/download/v0.9.0/Instinct-WorkBuddy.zip) | 保持 ZIP 完整，打开「专家·技能·连接器 → 技能 → 添加技能 → 上传技能」 |
| 从 AI 客户端唤起桌面伴侣 | [下载通用插件](https://github.com/leipengo/Instinct/releases/download/v0.9.0/Instinct-Plugin.zip) | 解压后按[插件指南](plugin/README.md)安装。插件脚本需要 Node.js 20+ |

> **v0.9.0 预览版**　Mac 包采用临时签名，未经 Apple 公证，本机 Gatekeeper 评估未通过。Windows 包未签名，尚未在 Windows 真机验收。遇到系统拦截，请保留安全设置，先试轻量版或[从源码构建](docs/build.md)。[文件校验值](https://github.com/leipengo/Instinct/releases/download/v0.9.0/SHA256SUMS.txt) · [测试范围](docs/verification.md)

## 它能帮你做什么

| 你正在做的事 | 一条可能的建议 | 你同意后得到什么 |
| --- | --- | --- |
| 网页和笔记之间来回切换 | 帮你做一份摘录模板 | 一份有来源、重点、备注的空白文档 |
| 反复比对两份资料 | 把两个窗口并排放好 | 本机调整两个符合条件的窗口，5 分钟内可恢复 |
| 把讨论整理成行动项 | 帮你列好待办清单 | 按任务、负责人、截止时间分栏的模板 |
| 反复修改相似的邮件 | 帮你写一份可复用的草稿 | 称呼和日期留空的草稿，由你填写和发送 |

上面是演示场景。模型看不到网页、聊天或邮件正文，所以不会把真实内容填入模板。只在正常浏览或线索不足时，合理的选择是保持安静。[查看完整提示、示例成品和一个不该提醒的例子 →](docs/examples.md)

## 日常怎么用

1. **选一个你已经在用的 AI。** 打开桌面版，点「调整」，选 Codex、Claude Code、Qoder 或 WorkBuddy。需要相应的命令行工具已经安装并登录，无需另装本地模型。
2. **点「一键开启」。** 卡片收起，平常在菜单栏或托盘。你可以暂停、结束常驻或切换客户端。切换时清空这一段活动，不自动改用其他 AI。退出应用后需重新开启。
3. **收到建议，决定这一次。** 点「这次不用」或忽略，任务就不会执行。点「一键授权」，这次建议只可使用一次，90 秒后失效。写好的内容直接交回所选客户端，无需填写问题或挑选文件。

| 客户端 | 桌面版写好后尝试打开 | 轻量版演示 |
| --- | --- | --- |
| Codex | 本次对话 | 预填新对话，由你发送 |
| Claude Code | 本次对话，需支持桌面接续 | 预填终端，由你确认 |
| Qoder | 新建的 TXT 文件 | 预填新对话，由你发送 |
| WorkBuddy | 由 WorkBuddy Code 生成的新 TXT 文件 | 「复制并打开」会替换剪贴板，需粘贴并发送 |

如果没有跳转，从菜单栏或托盘点「查看上次的文件」。文字保存在个人目录下的 `Instinct` 文件夹。只在 WorkBuddy 里导入技能可以处理聊天请求，主动提醒还需要桌面伴侣和可用的 WorkBuddy Code。[安装与切换指南](docs/guide.md)

## 隐私与费用

开启后，所选 AI 会收到应用名、切换顺序、次数和粗略时长。可以关闭键鼠是否活跃、剪贴板变化次数、窗口变化类型等附加信息。桌面观察不读取按键文字、剪贴板正文、窗口标题、屏幕、聊天或文件内容。

本机活动摘要每 15 分钟清空。锁屏、休眠或离开约 90 秒时暂停。Instinct 没有集中查看他人活动的后台。**应用名本身也可能敏感**，所选客户端可能联网、使用额度并保存会话。一次开启包含后续的模型判断，单次执行另需你同意。[具体数据范围和限制](docs/privacy.md)

## 一起开发 Instinct

我是 **Bravo Lei**。我想让 AI 在重复劳动刚出现时，就能提一个值得你点下去的建议。欢迎你带着一个「这里应该提醒我」或「这里请别打扰我」的例子来，一起把它做得更好。

- [分享一个场景](https://github.com/leipengo/Instinct/issues/new?template=scenario.md)，用虚构的应用名描述动作即可。
- [报告问题](https://github.com/leipengo/Instinct/issues/new?template=bug.md)，尤其欢迎 Windows 真机和四个客户端的使用反馈。
- [提交代码或文档](CONTRIBUTING.md)，可以先做英文界面、键盘操作、误提醒测试或新客户端适配。

由 **Bravo Lei** 发起并开发。Copyright © 2026 Bravo Lei. [MIT 开源许可](LICENSE)。第三方组件沿用各自的许可。
