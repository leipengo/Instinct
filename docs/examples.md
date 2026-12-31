# 用四个例子试试 Instinct

[English ↓](#english) · [首页](../README.md) · [下载轻量版](https://github.com/leipengo/Instinct/releases/download/v0.9.0/Instinct-Lite.html)

用系统浏览器打开下载的 HTML，点「换个例子」。右上角可随时换 AI。下图是轻量版的客户端选择和深色外观。

| 选一个 AI | 切换深色外观 |
| --- | --- |
| ![轻量版展示 Codex、Claude Code、Qoder 和 WorkBuddy 四个选择](images/lite-clients.jpg) | ![深色卡片展示摘录模板建议](images/lite-dark.jpg) |

四个例子来自[随包示例](../web/examples.json)。下面的成品是手写示意，实际措辞由所选模型决定。客户端名称只是示范，你可以用同一个 AI 试完全部例子。桌面版依据活动摘要判断，无法知道你读了什么，也没有按次数触发的固定规则。

### 1. 读网页，做笔记

> 你是不是正在一边看网页，一边记重点？我觉得这件事交给 Codex 会更好。<br>
> 帮你做一份摘录模板，把来源、重点和备注分开放。

```text
资料标题  ________        记录日期  ________
原文链接  ________
最值得记下的一点  ____________________________
原话或证据        ____________________________
我的理解          ____________________________
还需核实          ____________________________
```

你可以把它当作下一篇文章的空白笔记。Instinct 不会偷偷摘抄网页。

### 2. 来回对照两份资料

轻量版示例让 Claude Code 做一张对照清单。

| 对比项 | 资料 A | 资料 B | 差异 | 待核实 |
| --- | --- | --- | --- | --- |
| 适用范围 |  |  |  |  |
| 生效时间 |  |  |  |  |
| 例外情况 |  |  |  |  |

桌面版还有另一个可能的建议「把两个窗口并排放好」。当两个不同应用各有一个符合条件的普通窗口，同屏、重叠、可调整且权限允许时，确认后由本机排列。5 分钟内可点「恢复窗口原位」。如果你已自行移动窗口，旧恢复动作会失效。

### 3. 把讨论整理成待办

Qoder 可以先把需要确认的字段排好。没提供具体信息，就把它们留空。

```text
□ 要完成的事  ________
  负责人  ________     截止时间  ________
  需要谁配合  ________  完成标准  ________
  下次确认时间  ________
```

### 4. 反复改几封相似的邮件

![WorkBuddy 轻量示例，操作会替换剪贴板并尝试打开客户端](images/lite-mail.jpg)

轻量版里点「复制并打开」，会替换当前剪贴板。到 WorkBuddy 粘贴并发送。也可以在导入办公版技能后直接说「用 Instinct 帮我写一份跟进邮件，称呼和日期留空」。

```text
主题  关于 ________ 的进展确认

________，你好！

想跟你确认一下 ________ 目前的进展。如果方便，请在 ________ 前告诉我
已经完成的部分、下一步安排，以及是否有需要我配合的地方。

谢谢！
________
```

这是一份草稿。你自己填写、核对和发送。

### 什么情况下应该保持安静

打开浏览器读了一篇文章，切到笔记记了一行字，之后继续阅读。即使键盘有活动，也没有充分的重复迹象。这时模型应该选择等待。欢迎[提供一个更难判断的场景](https://github.com/leipengo/Instinct/issues/new?template=scenario.md)。

## English

Download [Instinct Lite](https://github.com/leipengo/Instinct/releases/download/v0.9.0/Instinct-Lite.html), open it locally and select **换个例子** (Next example). The menu in the upper right switches clients. The screenshots above show the current Chinese interface. These four [bundled scenarios](../web/examples.json) have illustrative outputs below. They are examples you can try with any client. The live model decides whether there’s enough evidence to help.

### 1. Reading and taking notes

The card might ask, “Are you switching between a web page and your notes? Codex could prepare a template for you.”

```text
Title ________    Date ________    Source ________
Key point _______________________________________
Supporting quote ________________________________
My interpretation _______________________________
What to check next ______________________________
```

The source page stays private. You fill in the fields yourself.

### 2. Comparing two documents

Try a blank comparison checklist in Claude Code.

| Criterion | Document A | Document B | Difference | Open question |
| --- | --- | --- | --- | --- |
| Scope |  |  |  |  |
| Effective date |  |  |  |  |
| Exceptions |  |  |  |  |

The desktop app can also offer to tile two eligible, overlapping windows from different apps on the same screen. With permission, Instinct applies the layout locally. You have five minutes to choose **恢复窗口原位** (Restore windows). Moving the windows yourself invalidates the old undo action.

### 3. Turning a discussion into tasks

Ask Qoder for a blank action list. The desktop app cannot see the discussion.

```text
[ ] Deliverable ________     Owner ________    Due ________
    Dependencies ________    Done when ____________________
    Next check-in _________________________________________
```

### 4. Reusing an email draft

In Lite, select **复制并打开** (Copy and open). This replaces the clipboard. Paste the task into WorkBuddy and send the prompt. With the standalone skill, try asking for a reusable follow-up email with blanks for the name and date.

```text
Subject  Checking in on ________

Hi ________,

Could you share a short update on ________ by ________?
I’d like to know what’s done, what’s next and where I can help.

Thanks,
________
```

You decide what to fill in and whether to send the email.

### When silence is useful

You read a page, switch to your notes once, write a sentence and go back to reading. A little keyboard activity is weak evidence of repetition. The model should wait. [Share a harder case](https://github.com/leipengo/Instinct/issues/new?template=scenario.md) with made-up details.
