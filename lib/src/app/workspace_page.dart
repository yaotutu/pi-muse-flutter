import 'package:material_ui/material_ui.dart';

import '../features/agenda/agenda.dart';
import '../features/app-update/app_update.dart';
import '../features/appearance/appearance.dart';
import '../features/browser/browser_controls.dart';
import '../features/notifications/notifications.dart';
import '../features/chat/chat_controller.dart';
import '../features/chat/chat_page.dart';
import '../features/chat/runs/session_schedules_tab.dart';
import '../features/chat/session_panel.dart';
import '../features/health/health_client.dart';
import '../features/health/health_page.dart';
import '../features/health/health_record_page.dart';
import '../features/health/health_record_preview.dart';
import '../features/workspace-files/workspace_files.dart';
import '../features/workspace-files/workspace_files_page.dart';
import '../network/api.dart';
import '../shared/workspace_events.dart';
import '../features/health/health_store.dart';
import 'adaptive_layout.dart';
import 'settings_page.dart';

/// 日程事项引用类型。与服务端聊天契约里的 `kind` 一致。
const _agendaRefKind = 'agenda_item';

/// 装配已连接的工作区，持有应用级导航与分栏状态。
class WorkspacePage extends StatefulWidget {
  const WorkspacePage({
    super.key,
    required this.chat,
    required this.api,
    required this.events,
    required this.appearance,
    required this.connectionBuilder,
    this.connectionUsesHttp = false,
    this.updates,
  });

  final ChatController chat;
  final MuseApi api;
  final Stream<WorkspaceEvent> events;
  final AppearanceSettings appearance;
  final WidgetBuilder connectionBuilder;
  final bool connectionUsesHttp;
  final AppUpdateController? updates;

  @override
  State<WorkspacePage> createState() => _WorkspacePageState();
}

class _WorkspacePageState extends State<WorkspacePage> {
  final _contentKey = GlobalKey();
  late final AgendaController _agenda = AgendaController(
    client: AgendaClient(widget.api),
    events: widget.events,
  );
  var _destination = WorkspaceDestination.chat;
  bool _agendaBuilt = false;
  bool _healthBuilt = false;
  late final _health = HealthStore(HealthClient(widget.api), widget.events);
  bool _sidebarPinned = true;
  SettingsSection _settingsSection = SettingsSection.appearance;

  @override
  void dispose() {
    _agenda.dispose();
    _health.dispose();
    super.dispose();
  }

  void _selectDestination(WorkspaceDestination destination) {
    if (destination == _destination) return;
    FocusManager.instance.primaryFocus?.unfocus();
    final returningToAgenda =
        _agendaBuilt && destination == WorkspaceDestination.agenda;
    setState(() {
      _destination = destination;
      if (destination == WorkspaceDestination.agenda) _agendaBuilt = true;
      if (destination == WorkspaceDestination.health) _healthBuilt = true;
    });
    // 首次进入由日程页加载，返回时回读当前范围。
    if (returningToAgenda) _agenda.refresh();
  }

  /// 业务引用的打开入口。按对象类型登记，聊天只渲染登记过的类型。
  BusinessRefNavigator get _businessRefNavigator => BusinessRefNavigator({
    _agendaRefKind: _openAgendaRef,
    'health_record': _openHealthRef,
  });

  Future<void> _openPreview(
    Future<bool?> Function() preview,
    WidgetBuilder details,
  ) async {
    FocusManager.instance.primaryFocus?.unfocus();
    if (await preview() != true || !mounted) return;
    await Navigator.of(context).push<void>(MaterialPageRoute(builder: details));
  }

  Future<void> _openHealthRef(BusinessRef ref) => _openPreview(
    () => showHealthRecordPreview(
      context,
      client: _health.client,
      recordId: ref.id,
    ),
    (_) => HealthRecordPage(store: _health, id: ref.id),
  );

  Future<void> _openAgendaRef(BusinessRef ref) => _openPreview(
    () => showAgendaItemPreview(context, agenda: _agenda, itemId: ref.id),
    (_) => AgendaItemPage(agenda: _agenda, itemId: ref.id),
  );

  void _openAgendaReceipt(
    String id,
    bool focusTime, {
    Widget? missingItemContext,
  }) {
    FocusManager.instance.primaryFocus?.unfocus();
    Navigator.of(context).push<void>(
      MaterialPageRoute(
        builder: (_) => AgendaItemPage(
          agenda: _agenda,
          itemId: id,
          focusTime: focusTime,
          missingItemContext: missingItemContext,
        ),
      ),
    );
  }

  void _openConnection(WorkspaceLayout layout) {
    if (layout.useSplitPane) {
      FocusManager.instance.primaryFocus?.unfocus();
      setState(() {
        _destination = WorkspaceDestination.settings;
        _settingsSection = SettingsSection.connection;
      });
      return;
    }
    Navigator.of(
      context,
    ).push<void>(MaterialPageRoute(builder: widget.connectionBuilder));
  }

  Widget _sessionPanel(BuildContext context, {bool inDrawer = false}) {
    void closeDrawer() => AdaptiveWorkspaceShell.closeDrawer(context);
    return SessionPanel(
      chat: widget.chat,
      onSessionOpened: inDrawer ? closeDrawer : null,
      onWorkspaceFiles: () {
        if (inDrawer) closeDrawer();
        Navigator.of(context).push<void>(
          MaterialPageRoute(
            builder: (_) =>
                WorkspaceFilesPage(files: WorkspaceFiles(widget.api)),
          ),
        );
      },
      onSettings: inDrawer
          ? () {
              closeDrawer();
              _selectDestination(WorkspaceDestination.settings);
            }
          : null,
    );
  }

  Widget _chatNavigation(WorkspaceLayout layout) => Builder(
    builder: (context) => IconButton(
      onPressed: () {
        FocusManager.instance.primaryFocus?.unfocus();
        if (layout.useSplitPane) {
          setState(() => _sidebarPinned = !_sidebarPinned);
        } else {
          AdaptiveWorkspaceShell.openDrawer(context);
        }
      },
      tooltip: layout.useSplitPane
          ? (_sidebarPinned ? '收起会话列表' : '展开会话列表')
          : '打开导航菜单',
      icon: Icon(
        layout.useSplitPane && _sidebarPinned ? Icons.menu_open : Icons.menu,
      ),
    ),
  );

  @override
  Widget build(BuildContext context) {
    final layout = WorkspaceLayout.of(context);
    final keyboardVisible = MediaQuery.viewInsetsOf(context).bottom > 0;
    final onChat = _destination == WorkspaceDestination.chat;
    return PopScope(
      canPop: onChat,
      onPopInvokedWithResult: (didPop, _) {
        if (didPop || onChat) return;
        if (_destination == WorkspaceDestination.agenda &&
            _agenda.closeSecondaryList()) {
          return;
        }
        _selectDestination(WorkspaceDestination.chat);
      },
      child: AdaptiveWorkspaceShell(
        layout: layout,
        destination: _destination,
        onDestinationSelected: _selectDestination,
        drawer: onChat
            ? Builder(
                builder: (context) => Drawer(
                  semanticLabel: '侧边导航',
                  child: SafeArea(
                    child: _sessionPanel(context, inDrawer: true),
                  ),
                ),
              )
            : null,
        onDrawerChanged: (open) {
          // 抽屉只改变当前路由的本地历史，主动同步 Android 的返回处理状态。
          NavigationNotification(canHandlePop: open).dispatch(context);
        },
        sidebar: onChat && layout.useSplitPane && _sidebarPinned
            ? Builder(builder: _sessionPanel)
            : null,
        hideBottomBar:
            _destination != WorkspaceDestination.settings && keyboardVisible,
        body: KeyedSubtree(
          key: _contentKey,
          child: AppBarTheme(
            data: AppBarTheme.of(
              context,
            ).copyWith(toolbarHeight: layout.toolbarHeight),
            child: BrowserControls(
              api: widget.api,
              events: widget.events,
              builder: (openBrowser, handoff) => Stack(
                fit: StackFit.expand,
                children: [
                  // 聊天页始终保留在树上，切到日程时草稿和阅读位置都不会丢。
                  Offstage(
                    offstage: !onChat,
                    child: TickerMode(
                      enabled: onChat,
                      child: ChatPage(
                        chat: widget.chat,
                        compact: keyboardVisible,
                        navigationLeading: _chatNavigation(layout),
                        onReconnect: () => _openConnection(layout),
                        onOpenAgendaItem: _openAgendaReceipt,
                        businessRefNavigator: _businessRefNavigator,
                        headerAction: NotificationsButton(
                          api: widget.api,
                          events: widget.events,
                          onOpenAgenda: (id, reminder) => _openAgendaReceipt(
                            id,
                            false,
                            missingItemContext: reminder,
                          ),
                        ),
                        notice: handoff,
                      ),
                    ),
                  ),
                  if (_agendaBuilt)
                    Offstage(
                      offstage: _destination != WorkspaceDestination.agenda,
                      child: TickerMode(
                        enabled: _destination == WorkspaceDestination.agenda,
                        child: LayoutBuilder(
                          builder: (context, constraints) => AgendaPage(
                            agenda: _agenda,
                            keyboardVisible: keyboardVisible,
                            showCalendarPane:
                                layout.useSplitPane &&
                                constraints.maxWidth >= 680,
                          ),
                        ),
                      ),
                    ),
                  if (_healthBuilt)
                    Offstage(
                      offstage: _destination != WorkspaceDestination.health,
                      child: TickerMode(
                        enabled: _destination == WorkspaceDestination.health,
                        child: HealthPage(
                          store: _health,
                          active: _destination == WorkspaceDestination.health,
                        ),
                      ),
                    ),
                  if (_destination == WorkspaceDestination.settings)
                    ListenableBuilder(
                      listenable: widget.chat,
                      builder: (_, _) => SettingsPage(
                        layout: layout,
                        selected: _settingsSection,
                        onSelected: (section) =>
                            setState(() => _settingsSection = section),
                        api: widget.api,
                        connectionExpired: widget.chat.expired,
                        connectionUsesHttp: widget.connectionUsesHttp,
                        connectionBuilder: widget.connectionBuilder,
                        appearance: widget.appearance,
                        updates: widget.updates,
                        onOpenBrowser: openBrowser,
                        schedulesBuilder: (context) => SessionSchedulesTab(
                          chat: widget.chat,
                          onOpenSession: (id) {
                            if (widget.chat.sessionEntry(id) == null) {
                              ScaffoldMessenger.of(context).showSnackBar(
                                const SnackBar(content: Text('所属会话暂不可用')),
                              );
                              return;
                            }
                            Navigator.of(
                              context,
                            ).popUntil((route) => route.isFirst);
                            widget.chat.select(id);
                            _selectDestination(WorkspaceDestination.chat);
                          },
                          onOpenAgenda: (id) =>
                              Navigator.of(context).push<void>(
                                MaterialPageRoute(
                                  builder: (_) => AgendaItemPage(
                                    agenda: _agenda,
                                    itemId: id,
                                  ),
                                ),
                              ),
                        ),
                      ),
                    ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
