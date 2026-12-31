# 隐私与授权

[English ↓](#english) · [回到首页](../README.md)

### 什么时候看，什么时候做

| 你的操作 | 发生的事 |
| --- | --- |
| 打开轻量版 | 仅展示随包例子。浏览器跳转由你触发，WorkBuddy 的「复制并打开」会替换剪贴板 |
| 打开桌面版，选择客户端 | 检查本机入口、兼容性和登录。选 WorkBuddy 会额外请求一次 OK 回复，不包含活动，可能使用额度 |
| 点「一键开启」 | 开始在本机汇总活动，定期请选定的 AI 判断。后续判断不逐次征求同意。可以暂停或结束 |
| 点「这次不用」或忽略卡片 | 不执行建议，不代发消息。一次提醒后至少 15 分钟不再判断 |
| 点「一键授权」 | 本机校验这一条建议、客户端和目标。一次有效，建议在 90 秒后过期。文字生成另调用一次模型，调整窗口只在本机完成 |

### 桌面观察的范围

- 核心摘要包含普通应用显示名或程序名、打开与退出次数、切入次数、最近的切换顺序和大致前台时长。每次最多 16 个应用、最近 12 次切入。
- 附加项可关闭。Mac 分别记录这段时间是否有打字、点击或滚动，Windows 合并为键鼠是否活跃。只有连续 15 秒的前台区间才参与判断，不明时标为未知。剪贴板仅统计观察到的变化，其他应用也会引起变化。
- 窗口信息仅报告切换、移动或缩放的类型和可并排的应用名。窗口身份、位置和尺寸仅供本机临时比较。Mac 没有辅助功能权限时略过窗口操作。
- 不记录按键文字、点击坐标、窗口标题、屏幕图像、聊天、网页、用户文件正文或剪贴板内容。桌面观察没有键盘钩子或集中上报后台。已知的密码管理器、身份验证程序等会被过滤。过滤并不完整，应用名也可能泄露工作信息。进入敏感场景前请先暂停。

### 频率、留存与停止

首次判断通常在开启约 20 秒后。有新信息时最多每 5 分钟判断一次。每 15 分钟清除一轮本机活动摘要，并继续下一轮，每轮最多 3 次。常驻没有倒计时，应用也不设置开机自启。

离开约 90 秒、锁屏、休眠或系统会话断开会暂停并清除当前活动。所有暂停原因解除后才继续。手动暂停需要本人手动恢复。切换客户端会清空当前摘要，失败时不会自动转发给其他客户端。

**所选 AI 可能联网并消耗额度。** 它对数据和会话的留存受自身设置和条款约束。暂停不能撤回已经提交的内容。Instinct 记住所选 AI，活动开关只保留在本次运行中，不写入活动历史。写作请求只包含已同意的任务和固定写作说明。Codex 和 Claude Code 可能保留写作会话。`~/Instinct` 或 `%USERPROFILE%\Instinct` 中的文档会在退出后保留。

可选插件的笔记整理是另一个主动操作。只有在对话中明确指定文字材料并要求整理时，才将这些材料的文字交给当前 AI。涉及他人或单位资料时，请事先确认有权使用。

## English

### When information is used

| Your action | What happens |
| --- | --- |
| Open Lite | Bundled examples only. Launching a client requires a click. The WorkBuddy demo replaces clipboard contents when you select Copy and open. |
| Choose a desktop client | The app checks availability, compatibility and login. WorkBuddy also receives a small OK probe without any activity data. This can use quota. |
| Enable reminders | Local summaries are periodically sent to the selected AI for a decision. Enabling covers recurring checks. You can pause or end them. |
| Dismiss or ignore | No task runs. Instinct waits at least 15 minutes after a suggestion before checking again. |
| Approve once | A one-use local grant binds the current suggestion, client and target. Offers expire in 90 seconds. Writing uses one additional model call. Window placement runs locally. |

### What observation includes

- The summary contains ordinary app names, launch and exit counts, foreground switches, their order and approximate active time. It covers up to 16 apps and the 12 most recent switches.
- Optional input signals report whether typing, clicks or scrolling occurred on Mac. Windows combines input into one activity flag. Only uninterrupted foreground periods of at least 15 seconds count. Ambiguous signals stay unknown. Clipboard change counts can include changes from other programs.
- Optional window signals describe switching, moving or resizing. Eligible app names may accompany a layout suggestion. Window identifiers and geometry stay local. On Mac, missing Accessibility permission disables window actions.
- Observation does not collect keystroke text, click coordinates, window titles, screen images, chats, page contents, file contents or clipboard contents. There is no keyboard hook or central activity dashboard. Known password managers and authentication apps are filtered. This list can be incomplete. App names alone may reveal sensitive work. Pause before sensitive activity.

### Frequency, retention and stopping

The first check is typically about 20 seconds after enabling. New activity can trigger at most one check every five minutes and three checks per 15-minute period. The local summary resets at each period boundary. Observation continues while enabled. Instinct does not register itself for automatic startup.

Screen lock, sleep, session disconnection or about 90 seconds of inactivity clears the current summary and pauses observation. All pause conditions must clear before resuming. A manual pause requires a manual resume. Switching clients clears the summary. A failed connection does not reroute work to another provider.

**Your AI client can use the network and incur charges.** Its own settings and terms govern retention. Pausing cannot withdraw information already sent. Instinct remembers the selected AI. Activity toggles last for the current run, and Instinct saves no activity history. Writing requests include the approved task and fixed writing instructions. Codex and Claude Code can save writing sessions. Files under `~/Instinct` or `%USERPROFILE%\Instinct` persist after quitting.

The optional plugin can separately organize text materials you explicitly name in chat. Their contents go to the current AI. Check you have permission before sharing anyone else’s material.
