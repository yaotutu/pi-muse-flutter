# Pi Muse Flutter

[简体中文](#简体中文) · [English](#english)

## 简体中文

Pi Muse 的 Flutter Android 客户端，通过 HTTP/SSE 连接自部署的 [Pi Muse 服务端](https://github.com/yaotutu/pi-muse)。应用 ID 为 `com.pimuse.pi_muse_flutter`。

### 安装与连接

1. 从 [Flutter Releases](https://github.com/yaotutu/pi-muse-flutter/releases) 下载 `app-release.apk` 并在 Android 上安装。覆盖安装要求包名与签名一致；若需要先卸载旧安装，卸载会清除本机应用数据。
2. 首次打开时输入手机能访问的服务端根地址与服务端访问密钥，点击「连接」。不要填写模型 API key。HTTP 不加密；优先使用可信网络或 HTTPS。
3. 在「聊天」发送一条消息。

操作说明统一在 [Pi Muse 用户手册](https://github.com/yaotutu/pi-muse/blob/main/docs/manual/index.md) 维护：

- [对话、会话与短信同步](https://github.com/yaotutu/pi-muse/blob/main/docs/manual/conversations-and-agents.md)
- [定时任务](https://github.com/yaotutu/pi-muse/blob/main/docs/manual/scheduled-tasks.md)可在「会话详情 → 定时任务」查看，列表按当前会话显示。到点后的后台执行可在「执行记录」查看，聊天可以同时进行。在「更多 → 定时任务」可查看工作区全部排期，包括可从原事项修改的日程提醒与只读系统任务。用户创建的任务可打开所属会话，有执行记录时可查看最近一次的结果与步骤。
- [日程、待办与提醒](https://github.com/yaotutu/pi-muse/blob/main/docs/manual/agenda.md)
- [附件、工作区文件与审批](https://github.com/yaotutu/pi-muse/blob/main/docs/manual/files-and-approvals.md)
- [外观、连接、MCP 与应用更新](https://github.com/yaotutu/pi-muse/blob/main/docs/manual/profile-and-settings.md)

### 界面

应用按 Material 3 Expressive 的导航、颜色和主要操作布局设计。竖屏和窄窗使用底栏，宽横屏使用左侧导航轨，空间充足时展开会话、日程和设置的分栏。「更多 → 外观」可跟随 Android 壁纸主题或选用固定配色，并单独设置浅色或深色模式。

### 健康

从工作区底栏或宽屏导航轨打开「健康」。点「健康档案」查看或修改出生日期、身高与备注；点「新增记录」选择身体、饮食、运动、睡眠、饮水、用药、症状或慢性状况，填写标题、发生时间和所需字段。列表显示已记录的关键数值，可按类别与 UTC 日期范围筛选。宽屏上，选中记录后可在列表旁查看详情。详情右上角可编辑，更多菜单中可发起删除，删除前需要确认。症状可关联一条饮食或运动记录；点击聊天中的健康记录引用会先弹出预览，点「查看详情」打开同一条记录的完整页面。

此功能需要支持健康 API 的服务端，档案和记录保存在服务端。客户端按设备时区显示发生时间，不提供诊断、趋势分析或梦境记录。

### 日程

打开「日程」时，手机单栏默认显示本周，平板横屏分栏默认显示本月，两种布局都选中今天。顶部可以切换日、周、月，旋转设备会保留手动选择的视图。日期格一次显示完整，事项保存在服务端。

- 周视图按天分组，日视图按时间点排列，月视图显示选中日期的事项。日视图和周视图可在日历上左滑到下一周、右滑到上一周，选中的星期几随周保留。日期格显示农历、节日及已公布的中国大陆放假和调休。
- 列表可切换「未完成」和「全部」，从列表顶部下拉刷新。顶部搜索跨日期匹配标题或备注，「未安排」可查看无日历日期的待办。
- 日程列表向右滑可显示完成或恢复按钮，向左滑可显示删除按钮。删除需确认，事项和关联提醒会一起移除。
- 事项详情页可改标题、备注、安排时间和截止时间，添加、修改或取消提醒，也能标记完成、重新打开和置顶；两种布局都把保存和完成操作固定在底部。标记完成会取消该事项尚未触发的提醒，重新打开不会恢复它们。
- 使用支持聊天业务引用的服务端查询日程时，点回复里的事项名称即可在聊天中预览时间、完成状态和备注，再点「查看详情」打开该事项。关闭预览或从详情返回时，可以从原来的位置继续阅读。记录事项成功后也可从回执卡片点「查看事项」或「修改时间」。

操作步骤见 [Pi Muse 用户手册：日程、待办与提醒](https://github.com/yaotutu/pi-muse/blob/main/docs/manual/agenda.md)，客户端实现约定见 [docs/agenda-client.md](docs/agenda-client.md)。

### 行为习惯

在「更多 → 子代理 → 短信助手」展开「已归纳行为习惯」，可查看全文、新增、编辑和确认删除。区块内显示待归纳反馈数量和最近结果，点待归纳数量可预览通知摘要和反馈，有待处理反馈时可选择「立即归纳」。

### 助手与用户资料

在「更多 → 助手」打开「助手人设」或「我的资料」。点「编辑」修改，保存只更新当前资料。同一菜单中的「助手指令」可查看或编辑共享指令，保存后各会话从下一轮读取。

### 长期记忆

从「更多 → 助手 → 记忆」搜索、新增、修改或删除服务端长期记忆。跨端编辑冲突时，核对最新内容后再保存草稿。打开「整理建议」可查看 Dream 建议的完整内容，并逐条采纳或忽略。

### 通知

聊天顶部的铃铛汇总日程提醒和主动通知的定时任务结果。可筛选未读、展开正文预览，或把当前通知全部标为已读。展开预览保留未读，点开单条通知后标为已读。

### 浏览器接管

服务端启用浏览器后，可从「更多 → 共享浏览器」主动打开操控页。助手请求人工接管时，聊天中会显示原因及「打开操控页」。操控页在 Pi Muse 内打开。处理后点「我已完成」，再点「返回聊天」。

### 本地开发

使用 [CI 声明的 Flutter 版本](.github/workflows/ci.yml)、JDK 17 和 Android SDK；运行应用时需要 Android 设备或模拟器。在本目录执行：

```sh
flutter pub get
flutter analyze
flutter test
flutter build apk --debug
flutter run -d <android-device-id>
```

本地设备验收优先使用 `TB300FU` 实体平板：用 `adb devices -l` 确认识别为 `device`，并将其设备序列号传给 `flutter run -d`。仅在平板无法连接时回退到模拟器。

Android 冷启动画面使用独立的高清企鹅素材，背景跟随系统浅色或深色模式。

模拟器卡在启动画面时，可加 `--no-enable-impeller --enable-software-rendering` 复验。Debug APK 位于 `build/app/outputs/flutter-apk/app-debug.apk`。

模块职责、门禁和真实验收见 [AGENTS.md](AGENTS.md)，签名与发版见 [Android 发布指南](docs/android-release.md)。

## English

The Pi Muse Flutter client for Android connects to a self-hosted [Pi Muse server](https://github.com/yaotutu/pi-muse) over HTTP/SSE. Its application ID is `com.pimuse.pi_muse_flutter`.

### Install and connect

1. Download `app-release.apk` from [Flutter Releases](https://github.com/yaotutu/pi-muse-flutter/releases) and install it on Android. Updating in place requires the same application ID and signing certificate. If you need to uninstall an existing build first, uninstalling clears the app's local data.
2. On first launch, enter the server base address reachable from the phone and the server access key, then tap **连接** (Connect). Do not enter the model API key. Plain HTTP is not encrypted; use a trusted network or HTTPS.
3. Send a message in **聊天** (Chat).

The [Pi Muse user manual](https://github.com/yaotutu/pi-muse/blob/main/docs/manual/en/index.md) is the source for usage instructions:

- [Chat, sessions, and SMS sync](https://github.com/yaotutu/pi-muse/blob/main/docs/manual/en/conversations-and-agents.md)
- [Scheduled tasks](https://github.com/yaotutu/pi-muse/blob/main/docs/manual/en/scheduled-tasks.md) for the current conversation appear under 会话详情 → 定时任务 (Session details → Scheduled tasks). Background runs appear in the execution history while chat remains available. More → Scheduled tasks lists workspace schedules, including agenda reminders and read-only system schedules. For user-created tasks, open the owning conversation or view the latest recorded run and its steps.
- [Agenda, to-dos, and reminders](https://github.com/yaotutu/pi-muse/blob/main/docs/manual/en/agenda.md)
- [Attachments, workspace files, and approvals](https://github.com/yaotutu/pi-muse/blob/main/docs/manual/en/files-and-approvals.md)
- [Appearance, connection, MCP, and app updates](https://github.com/yaotutu/pi-muse/blob/main/docs/manual/en/profile-and-settings.md)

### Interface

The app follows Material 3 Expressive guidance for navigation, color, and primary actions. Portrait and narrow windows use a bottom bar, wide landscape windows use a left rail, and expanded windows show side-by-side panes for chat, agenda, and settings. Open **更多 → 外观** (More → Appearance) to follow Android wallpaper colors or choose a fixed palette, with a separate light or dark mode preference.

### Health

Open 健康 (Health) from the workspace navigation to view or edit your profile and log body measurements, meals, exercise, sleep, water, medication, symptoms, or chronic conditions. The list shows key values and supports category and UTC date range filters. On wide screens, select a record to read its details alongside the list. Use Edit in the detail header or Delete in the overflow menu. Deletion requires confirmation. A symptom can link to a meal or exercise record. Tap a health record reference in chat to preview it, then choose View details to open the full record.

This feature requires a server with the Health API. The server stores the profile and records; the app shows timestamps in the device time zone. It does not provide diagnoses, trend analysis, or dream tracking.

### Agenda

Open 日程 (Agenda) to see the current week in a single pane or the current month in tablet landscape split view. Both select today. Switch between day, week, and month in the toolbar. Rotating the device keeps a manually chosen view. The full date grid stays visible, and items live on the server.

- The week view groups items by day, the day view sorts entries by time, and the month view shows items for the selected date. In day and week views, swipe left on the calendar for the next week or right for the previous week. The selected weekday stays the same. Date cells show the Chinese lunar calendar, festivals, and published days off and makeup workdays in mainland China.
- Switch between 未完成 (Unfinished) and 全部 (All), or pull down from the top of the list to refresh. Use the toolbar to search titles and notes across dates or open 未安排 (Unscheduled) to see to-dos without a calendar date.
- The item page edits the title, notes, schedule, and deadline, adds, moves, or cancels reminders, and marks the item complete, reopens it, or pins it. Save and Mark complete stay at the bottom in both layouts. Completing an item cancels its pending reminders; reopening does not restore them.
- Swipe an agenda row right to reveal completion or reopening, or left to reveal deletion. Confirm deletion to remove the item and its reminders.
- When the server supports chat references, you can tap a completed or unfinished item’s name in an agenda reply to preview it in the chat. Tap 查看详情 (View details) to open the item page. After saving an item, you can also open it with 查看事项 (View item) or 修改时间 (Edit time) on the receipt card.

See the [Pi Muse manual: Agenda, to-dos, and reminders](https://github.com/yaotutu/pi-muse/blob/main/docs/manual/en/agenda.md) for the steps and [docs/agenda-client.md](docs/agenda-client.md) for the client implementation rules.

### Behavioral habits

In More → Subagents → SMS assistant, expand the behavioral habits section to view, add, edit, or confirm deletion of a habit. The section shows the pending feedback count and the last result. Tap the pending count to preview notification summaries and feedback. Select 立即归纳 (Consolidate now) when feedback is pending.

### Assistant and user profiles

In More → Assistant, open the assistant persona or your profile. Saving updates only the selected profile. Open Assistant instructions in the same menu to edit the shared instructions. Conversations read the saved instructions on their next turn.

### Long-term memory

Open More → Assistant → Memory to search, add, edit, or delete server-side memories. Review the latest entry before saving your draft after an edit conflict. Open 整理建议 (Review suggestions) to preview individual Dream suggestions and apply or dismiss them.

### Notifications

Use the bell in Chat to see agenda reminders and scheduled task results that requested notification. Filter to unread, expand a preview, or mark all current notifications as read. Expanding a preview keeps the item unread. Opening an item marks it as read.

### Browser handoff

When the server enables its browser, open the viewer from More → Shared browser. If the assistant requests a handoff, Chat shows the reason and an action to open the viewer. The viewer opens inside Pi Muse. Tap 「我已完成」 (Done) when finished, then return to Chat.

### Local development

Use the [Flutter version pinned in CI](.github/workflows/ci.yml), JDK 17, and the Android SDK. Running the app requires an Android device or emulator. Run the commands in the Chinese section above from this repository root.

For local device acceptance, use the physical `TB300FU` tablet first. Check that `adb devices -l` lists it as `device` and pass its serial to `flutter run -d`. Use an emulator only if the tablet cannot connect.

The Android cold-start screen uses a dedicated high-resolution penguin image and follows the system light or dark mode.

If the emulator stalls at the splash screen, retry `flutter run` with `--no-enable-impeller --enable-software-rendering`. The Debug APK is at `build/app/outputs/flutter-apk/app-debug.apk`.

See [AGENTS.md](AGENTS.md) for module ownership, checks, and acceptance, and the [Android release guide](docs/android-release.md) for signing and releases.
