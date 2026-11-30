# 日程客户端实现约定

「日程」是客户端的独立功能页，事项的事实归服务端所有。本页记录客户端侧的模块划分、接口映射与一致性规则；面向用户的操作说明在服务端仓库的[用户手册](https://github.com/yaotutu/pi-muse/blob/main/docs/manual/agenda.md)。

## 模块划分

| 路径 | 职责 |
| --- | --- |
| `lib/src/features/agenda/agenda.dart` | 功能导出入口。 |
| `lib/src/features/agenda/agenda_client.dart` | 事项接口适配，只调用服务端契约里已有的端点。 |
| `lib/src/features/agenda/agenda_controller.dart` | 事项的本地状态：筛选、搜索、日周月切换、所选日期、待打开的事项，以及写操作后的回读。 |
| `lib/src/features/agenda/agenda_models.dart` | 事项、安排、截止、提醒的数据类型与解析。 |
| `lib/src/features/agenda/agenda_page.dart` | 日程入口、分栏和事项导航。 |
| `lib/src/features/agenda/agenda_calendar.dart` | 共享日期范围和安排、截止、提醒的日历投影。 |
| `lib/src/features/agenda/agenda_calendar_view.dart`、`agenda_list.dart` | 日期导航和日期格、整周分组和日时间线。 |
| `lib/src/features/agenda/agenda_chinese_calendar.dart` | 离线农历、传统节日和中国大陆年度休班数据。 |
| `lib/src/features/agenda/agenda_item_page.dart` | 事项详情页，新建与编辑共用。 |
| `lib/src/shared/agenda_moment.dart` | 时间解析与展示文案。 |
| `lib/src/shared/agenda_receipt.dart` | 聊天事项回执模型，以及从消息和事件中取回执的规则。 |
| `lib/src/shared/workspace_events.dart` | 连接级通知事件记录，`AgendaController` 按事件名订阅同一条流。 |
| `lib/src/features/chat/agenda_receipt_card.dart` | 聊天里的事项卡片。 |

`lib/src/features/chat/` 依赖 `lib/src/shared/`，`lib/src/features/agenda/` 不反向依赖聊天模块。应用层把聊天中的打开请求接到日程详情视图。

## 接口映射

| 客户端动作 | 服务端接口 |
| --- | --- |
| 列表与日历读取 | `GET /api/agenda/items`，参数 `status`（`open`/`all`）、`q`、`from`、`to` |
| 打开一条事项 | `GET /api/agenda/items/:id` |
| 新建事项 | `POST /api/agenda/items` |
| 删除事项 | `DELETE /api/agenda/items/:id`，确认后删除事项与关联提醒 |
| 修改、完成、置顶 | `PATCH /api/agenda/items/:id`，只发送真正变化的字段 |
| 新建提醒 | `POST /api/agenda/items/:id/reminders` |
| 修改提醒 | `PATCH /api/agenda/items/:id/reminders/:reminderId` |
| 取消提醒 | `DELETE /api/agenda/items/:id/reminders/:reminderId` |

日期视图按可见周条或月历读取全部事项（`status=all`），`from` 含、`to` 不含。日期格和事项列表共享响应，列表默认展示未完成事项。搜索和「未安排」跨日期读取，并把状态筛选交给服务端。切换范围期间按请求归属丢弃迟到结果。

## 时间处理

- 只选到天的时间写 `{"type":"date","start":"YYYY-MM-DD"}`；带时刻写 `{"type":"time","start":"YYYY-MM-DDTHH:mm","timeZone":"Asia/Shanghai"}`。时区来自事项现有设置或实例，最终时刻由服务端解释。
- 客户端通过日期与时刻选择器新增和修改绝对提醒，取消选择器会放弃写入。相对提醒随安排或截止时间变动，可在客户端查看和取消。
- 详情保留带偏移时刻的原钟点。日期归属、日视图时间点和今天按实例时区计算。跨天安排覆盖范围内的各天；日视图先列全天，再按当地时分秒排列有时刻的事项。
- 农历使用 `lunar` 离线计算，法定放假和补班按自然日应用 2025–2027 年国务院办公厅通知。新年度发布后据官方通知维护年度数据和回归测试。其他年份仍显示农历和传统节日。

## 一致性规则

- **写入成功即回读**：写操作成功后先把服务端返回的事项合并进本地列表，再整体刷新一次；列表和日历始终反映服务端事实。
- **结果未明不重发**：超时、断网或 5xx 时不重发写请求，改为重新读取权威状态，并提示用户核对后再操作。
- **连接级失效通知**：通知流复用连接控制器已有的 `/api/events`，不另开连接。收到 `agenda_updated` 后整页失效重读；通知丢失由下次刷新兜底。
- **回执按 ID 去重**：聊天运行期间收到的 `CUSTOM`（`name: "agenda_receipt"`）回执与历史助手消息上的 `agendaReceipt` 是同一份回执，按 `id` 去重，只渲染一张卡片。事件里的 `value` 是回执对象。
- **回执只是快照**：卡片只展示服务端返回的保存结果；「查看事项」和「修改时间」都按回执里的 `itemId` 打开同一条事项，读写以服务端保存的事实为准。

## 导航与深链

「日程」是一级入口；聊天页始终保留在组件树上，切到日程时草稿和阅读位置不丢失。聊天卡片请求打开事项时，工作区切到「日程」并推入事项详情页；带「修改时间」的动作打开时定位到时间设置区。

聊天正文的业务引用由 AG-UI `CUSTOM business_references` 或权威会话历史交付。客户端校验文字与范围一致性，仅将支持的引用渲染为入口。点引用后，工作区在聊天上方打开只读预览，按事项 ID 回读并展示标题、完成状态、安排、截止和简短备注。读取失败时可以关闭或重试。点「查看详情」才打开该事项的详情页，并重新读取最新状态。关闭预览或从详情返回时，保留当前聊天和原来的阅读位置。无有效引用的消息保留正文。

## 响应式布局

日程首页与详情按 Android 窗口尺寸分级和页面可用空间适配。

- **判定条件**。窗口宽至少 840dp、高至少 480dp 才启用双栏，并且日程页可用宽至少 680dp、详情页可用宽至少 640dp。窗口尺寸不受软键盘影响，页面宽度计入 96dp 左侧导航轨与安全区域。`TB300FU` 平板横屏约 962×601dp，两页走双栏，手机竖屏走单列。
- **日程页**。首次进入时选中今天，单栏默认显示本周，双栏默认显示本月。布局切换时会保留选中日期和手动选择的视图。日、周、月切换与「未安排」、搜索同在顶部，周视图点日期定位到当天分组。日视图和周视图的日历区域左滑到下一周、右滑到上一周，保留选中日期的星期几。日视图的箭头仍按天翻页。双栏时左边 360dp 显示周条或月历，右边是列表。窄屏按上下布局。日期格在可用高度内一次排完，事项列表单独滚动，从列表顶部下拉刷新当前查询。搜索和「未安排」使用全宽列表，返回恢复日历视图。新建事项预填所选的日期，从「未安排」新建时日期留空。
- **事项详情页**。双栏时左侧编辑标题与备注，右侧编辑安排、截止和提醒；窄屏使用单列滚动表单。两种布局的「保存」与「标记完成」都固定在底部，键盘弹起时仍可操作。详情读取失败时显示重试，不显示空白编辑表单。
- **聊天日程预览**。同一窗口内所有日程预览共用宽度、高度和底部操作区。窗口空间不足时按边距收窄或缩短，较长内容在卡片内滚动。`test/app/business_ref_navigation_test.dart` 对比长短内容的卡片和按钮位置，并覆盖窄窗和放大字号。
- **列表快捷操作**。点按打开详情，向右滑露出完成或恢复，向左滑露出删除。滑动只展开操作，删除与详情共用确认弹窗。写操作沿用控制器的权威回读。
- **事项操作**。单栏和分栏共用筛选、搜索、置顶、完成、提醒和深链入口，以及相同的读写规则。

[页面测试](../test/features/agenda/agenda_page_test.dart)覆盖单栏默认周视图、分栏默认月视图、旋转保留手动选择、窄屏完整日期格、搜索和下拉刷新。[控制器测试](../test/features/agenda/agenda_test.dart)覆盖通知回读、旧查询响应丢弃和写入结果未明时的回读。[聊天导航测试](../test/app/business_ref_navigation_test.dart)覆盖预览与详情按 ID 打开、返回保留阅读位置，以及长短内容的预览尺寸和操作位置一致。后续功能可沿用这些测试入口和样例。

## 验收

代码变更后执行 `flutter analyze`、`flutter test` 和 `flutter build apk --debug`；涉及界面变化时在 `TB300FU` 实体平板上核对日周月视图、农历与休班标记、列表筛选、新建与编辑提醒，以及聊天引用的预览、关闭和查看对应事项详情。另核对回执卡片能打开同一条事项。
