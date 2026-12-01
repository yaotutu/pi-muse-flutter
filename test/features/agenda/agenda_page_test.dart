import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:pi_muse_flutter/src/app/workspace_page.dart';
import 'package:pi_muse_flutter/src/features/agenda/agenda.dart';
import 'package:pi_muse_flutter/src/features/agenda/agenda_calendar.dart';
import 'package:pi_muse_flutter/src/features/appearance/appearance.dart';
import 'package:pi_muse_flutter/src/features/chat/chat_controller.dart';
import 'package:pi_muse_flutter/src/network/api.dart';
import 'package:pi_muse_flutter/src/shared/agenda_receipt.dart';

import '../../support/agenda_test_api.dart';

/// 生成一条测试事项。
Map<String, dynamic> agendaItem(
  String id,
  String title, {
  String? notes,
  String? schedule,
}) => {
  'id': id,
  'title': title,
  'notes': notes,
  'schedule': schedule == null
      ? null
      : {'type': 'date', 'start': schedule, 'timeZone': 'Asia/Shanghai'},
  'due': null,
  'pinnedAt': null,
  'completedAt': null,
  'createdAt': '2026-03-01T00:00:00Z',
  'updatedAt': '2026-03-01T00:00:00Z',
  'reminders': <Json>[],
};

String _today() =>
    formatAgendaDate(agendaTimeInZone(DateTime.now(), 'Asia/Shanghai')!);

void main() {
  testWidgets('deleted agenda reminder keeps its snapshot without retry', (
    tester,
  ) async {
    final api = AgendaTestApi();
    final agenda = AgendaController(
      client: AgendaClient(api),
      events: const Stream.empty(),
    );
    addTearDown(api.close);
    addTearDown(agenda.dispose);
    await tester.pumpWidget(
      MaterialApp(
        home: AgendaItemPage(
          agenda: agenda,
          itemId: 'deleted',
          missingItemContext: const Text('原始提醒内容'),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('事项不存在或已被删除'), findsOneWidget);
    expect(find.text('原始提醒内容'), findsOneWidget);
    expect(find.text('重试'), findsNothing);
  });

  testWidgets(
    'agenda row swipes reveal actions and deletion needs confirmation',
    (tester) async {
      final api = AgendaTestApi()
        ..items = [agendaItem('item', '横滑验证', schedule: _today())];
      final agenda = AgendaController(
        client: AgendaClient(api),
        events: const Stream.empty(),
      );
      addTearDown(agenda.dispose);
      await tester.pumpWidget(
        MaterialApp(
          home: AgendaPage(
            agenda: agenda,
            keyboardVisible: false,
            showCalendarPane: false,
          ),
        ),
      );
      await tester.pumpAndSettle();
      final title = find.text('横滑验证');
      expect(find.byType(Checkbox), findsNothing);
      await tester.drag(title, const Offset(160, 0));
      await tester.pumpAndSettle();
      expect(api.agendaWrites, isEmpty);
      await tester.tap(find.text('标记完成'));
      await tester.pumpAndSettle();
      expect(api.agendaWrites.single.$2?['completed'], true);
      agenda.setScope(AgendaScope.all);
      await tester.pumpAndSettle();
      await tester.drag(title, const Offset(160, 0));
      await tester.pumpAndSettle();
      await tester.tap(find.text('恢复为未完成'));
      await tester.pumpAndSettle();
      expect(api.agendaWrites.last.$2?['completed'], false);
      for (final confirm in [false, true]) {
        await tester.drag(title, const Offset(-160, 0));
        await tester.pumpAndSettle();
        await tester.tap(find.text('删除'));
        await tester.pumpAndSettle();
        expect(api.agendaWrites, hasLength(2));
        final dialog = find.byType(AlertDialog);
        await tester.tap(
          find.descendant(
            of: dialog,
            matching: find.text(confirm ? '删除' : '取消'),
          ),
        );
        await tester.pumpAndSettle();
      }
      expect(api.agendaWrites.last, ('/api/agenda/items/item', null));
      expect(title, findsNothing);
    },
  );

  testWidgets('calendar swipes flip adjacent weeks and preserve the weekday', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(390, 780);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final api = AgendaTestApi()
      ..items = [
        agendaItem('current', '本周事项', schedule: '2026-12-30'),
        agendaItem('next', '下周事项', schedule: '2027-01-06'),
      ];
    final agenda = AgendaController(
      client: AgendaClient(api),
      events: const Stream.empty(),
      now: () => DateTime.utc(2026, 12, 30, 4),
    );
    addTearDown(agenda.dispose);
    await tester.pumpWidget(
      MaterialApp(
        home: AgendaPage(
          agenda: agenda,
          keyboardVisible: false,
          showCalendarPane: false,
        ),
      ),
    );
    await tester.pumpAndSettle();
    final calendar = find.byKey(const Key('agenda-calendar'));
    final list = find.byType(RefreshIndicator);
    const left = Offset(-140, 0);
    const right = Offset(140, 0);

    expect(find.text('本周事项'), findsOneWidget);
    await tester.drag(calendar, left);
    await tester.pumpAndSettle();
    expect(agenda.view, AgendaView.week);
    expect(agenda.selectedDay, DateTime(2027, 1, 6));
    expect(api.agendaQueries.last?['from'], '2027-01-04');
    expect(find.text('下周事项'), findsOneWidget);
    expect(find.text('本周事项'), findsNothing);
    await tester.drag(calendar, right);
    await tester.pumpAndSettle();
    expect(agenda.selectedDay, DateTime(2026, 12, 30));

    await tester.tap(find.byTooltip('日视图'));
    await tester.pumpAndSettle();
    final wednesday = find.byKey(const ValueKey('agenda-day-2026-12-30'));
    await tester.drag(wednesday, left);
    await tester.pumpAndSettle();
    expect(find.text('2027年1月6日'), findsOneWidget);
    expect(find.text('下周事项'), findsOneWidget);
    await tester.drag(calendar, right);
    await tester.pumpAndSettle();
    expect(agenda.selectedDay, DateTime(2026, 12, 30));

    await tester.drag(calendar, const Offset(26, 0));
    await tester.drag(list, left);
    await tester.pumpAndSettle();
    expect(agenda.selectedDay, DateTime(2026, 12, 30));
    await tester.tap(find.byTooltip('下一天'));
    await tester.pumpAndSettle();
    expect(agenda.selectedDay, DateTime(2026, 12, 31));
    await tester.tap(wednesday);
    await tester.pumpAndSettle();
    expect(find.text('本周事项'), findsOneWidget);
    final reads = api.agendaQueries.length;
    await tester.drag(list, const Offset(0, 220));
    await tester.pumpAndSettle();
    expect(api.agendaQueries, hasLength(reads + 1));
    expect(agenda.selectedDay, DateTime(2026, 12, 30));

    await tester.tap(find.byTooltip('月视图'));
    await tester.pumpAndSettle();
    await tester.drag(calendar, left);
    await tester.pumpAndSettle();
    expect(agenda.selectedDay, DateTime(2026, 12, 30));
  });

  testWidgets(
    'phone keeps all six calendar rows visible and refreshes the list',
    (tester) async {
      tester.view.physicalSize = const Size(320, 568);
      tester.view.devicePixelRatio = 1;
      tester.view.padding = const FakeViewPadding(top: 24, bottom: 24);
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      addTearDown(tester.view.resetPadding);
      final api = AgendaTestApi();
      final agenda = AgendaController(
        client: AgendaClient(api),
        events: const Stream.empty(),
        now: () => DateTime.utc(2027, 5, 1, 4),
      );
      addTearDown(agenda.dispose);
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            bottomNavigationBar: const SizedBox(height: 80),
            body: AgendaPage(
              agenda: agenda,
              keyboardVisible: false,
              showCalendarPane: false,
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      final appBar = find.byType(AppBar);
      final calendar = find.byKey(const Key('agenda-calendar'));
      final search = find.byTooltip('搜索事项');
      final undated = find.widgetWithText(TextButton, '未安排');
      for (final control in [
        for (final mode in AgendaView.values) find.byTooltip('${mode.label}视图'),
        search,
        undated,
      ]) {
        expect(find.descendant(of: appBar, matching: control), findsOneWidget);
        expect(control.hitTestable(), findsOneWidget);
      }
      expect(find.widgetWithText(TextButton, '今天'), findsNothing);
      expect(find.byTooltip('刷新日程'), findsNothing);
      await tester.tap(find.byTooltip('月视图'));
      await tester.pumpAndSettle();

      final list = find.descendant(
        of: find.byType(RefreshIndicator),
        matching: find.byType(Scrollable),
      );
      final calendarRect = tester.getRect(calendar);
      expect(tester.getTopLeft(list).dy, greaterThan(calendarRect.bottom));
      expect(
        find.descendant(of: calendar, matching: find.byType(Scrollable)),
        findsNothing,
      );
      final dates = agendaDays(agenda.visibleRange).toList();
      expect(dates, hasLength(42));
      for (final day in dates) {
        final cell = find.byKey(
          ValueKey('agenda-day-${formatAgendaDate(day)}'),
        );
        expect(cell.hitTestable(), findsOneWidget);
        expect(tester.getBottomLeft(cell).dy, lessThan(calendarRect.bottom));
      }
      expect(find.text('休'), findsWidgets);
      expect(find.text('班'), findsWidgets);
      await tester.tap(find.byKey(const ValueKey('agenda-day-2027-05-31')));
      await tester.pumpAndSettle();
      expect(agenda.selectedDay, DateTime(2027, 5, 31));
      expect(find.text('这一天没有事项'), findsOneWidget);

      final readsBeforeRefresh = api.agendaQueries.length;
      api.items = [agendaItem('refreshed', '刚同步的事项', schedule: '2027-05-31')];
      await tester.drag(list, const Offset(0, 250));
      await tester.pumpAndSettle();
      expect(api.agendaQueries, hasLength(readsBeforeRefresh + 1));
      expect(find.text('刚同步的事项'), findsOneWidget);
      expect(tester.getRect(calendar), calendarRect);
    },
  );

  testWidgets(
    'calendar modes share a date and support festivals and undated items',
    (tester) async {
      tester.view.physicalSize = const Size(390, 844);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final api = AgendaTestApi()
        ..items = [
          agendaItem('holiday', '拜年', schedule: '2026-02-17'),
          {
            ...agendaItem('timed', '家庭聚会'),
            'schedule': {'type': 'time', 'start': '2026-02-17T07:00:00Z'},
            'due': {'type': 'time', 'value': '2026-02-17T09:30:00Z'},
            'reminders': [
              {
                'id': 'r',
                'kind': 'absolute',
                'fireAt': '2026-02-17T01:00:00Z',
                'status': 'pending',
              },
            ],
          },
          agendaItem('other', '周三的事项', schedule: '2026-02-18'),
          agendaItem('undated', '无日期的待办'),
        ];
      final agenda = AgendaController(
        client: AgendaClient(api),
        events: const Stream.empty(),
        now: () => DateTime.utc(2026, 2, 15, 16, 30),
      );
      addTearDown(agenda.dispose);
      await tester.pumpWidget(
        MaterialApp(
          home: AgendaPage(
            agenda: agenda,
            keyboardVisible: false,
            showCalendarPane: false,
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(agenda.view, AgendaView.week);
      expect(agenda.selectedDay, DateTime(2026, 2, 16));
      expect(api.agendaQueries.single, {
        'status': 'all',
        'from': '2026-02-16',
        'to': '2026-02-23',
      });
      expect(find.text('拜年'), findsOneWidget);
      expect(find.text('周三的事项'), findsOneWidget);
      expect(find.text('无日期的待办'), findsNothing);

      api.agendaReadFailure = const ApiException(0);
      await agenda.refresh();
      await tester.pumpAndSettle();
      expect(find.text('无法连接到服务器'), findsOneWidget);
      expect(find.text('拜年'), findsOneWidget);
      api.agendaReadFailure = null;
      await agenda.refresh();
      await tester.pumpAndSettle();
      expect(find.text('无法连接到服务器'), findsNothing);
      final readsBeforeSelection = api.agendaQueries.length;

      await tester.tap(find.byKey(const ValueKey('agenda-day-2026-02-17')));
      await tester.pumpAndSettle();
      expect(find.textContaining('农历正月初一'), findsOneWidget);
      expect(find.textContaining('春节放假'), findsOneWidget);
      expect(find.text('拜年').hitTestable(), findsOneWidget);
      expect(api.agendaQueries, hasLength(readsBeforeSelection));

      await tester.tap(find.byTooltip('日视图'));
      await tester.pumpAndSettle();
      expect(agenda.selectedDay, DateTime(2026, 2, 17));
      expect(find.text('全天'), findsOneWidget);
      final reminder = find.text('09:00 提醒');
      final schedule = find.text('15:00 安排');
      expect(
        tester.getTopLeft(reminder).dy,
        lessThan(tester.getTopLeft(schedule).dy),
      );
      expect(find.text('周三的事项'), findsNothing);

      await tester.tap(find.text('月'));
      await tester.pumpAndSettle();
      expect(agenda.selectedDay, DateTime(2026, 2, 17));
      expect(api.agendaQueries.last, {
        'status': 'all',
        'from': '2026-01-26',
        'to': '2026-03-02',
      });
      expect(find.text('2026年2月'), findsOneWidget);
      expect(find.text('拜年'), findsOneWidget);
      await tester.tap(find.widgetWithText(TextButton, '未安排'));
      await tester.pumpAndSettle();
      expect(find.text('无日期的待办'), findsOneWidget);
      expect(find.text('家庭聚会'), findsNothing);
      expect(api.agendaQueries.last, {'status': 'open'});
      await tester.tap(find.byTooltip('Back'));
      await tester.pumpAndSettle();
      expect(agenda.view, AgendaView.month);
      expect(agenda.selectedDay, DateTime(2026, 2, 17));

      await tester.tap(find.widgetWithText(FloatingActionButton, '新建事项'));
      await tester.pumpAndSettle();
      expect(
        tester
            .widget<AgendaItemPage>(find.byType(AgendaItemPage))
            .initialScheduleDay,
        DateTime(2026, 2, 17),
      );
    },
  );

  testWidgets('the agenda destination lists items and keeps the chat draft', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(390, 780);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final api = AgendaTestApi()
      ..items = [
        {
          'id': 'item',
          'title': '取快递',
          'notes': null,
          'schedule': {
            'type': 'date',
            'start': _today(),
            'timeZone': 'Asia/Shanghai',
          },
          'due': null,
          'pinnedAt': null,
          'completedAt': null,
          'createdAt': '2026-03-01T00:00:00Z',
          'updatedAt': '2026-03-01T00:00:00Z',
          'reminders': <Json>[],
        },
      ];
    final chat = ChatController(api, () => api)..synchronized = true;
    chat.active.revision = 'revision';
    chat.active.dirty = false;
    final appearance = AppearanceSettings(
      readPalette: () async => null,
      writePalette: (_) async {},
    );
    addTearDown(chat.dispose);
    addTearDown(appearance.dispose);
    await tester.pumpWidget(
      MaterialApp(
        home: WorkspacePage(
          chat: chat,
          api: chat.api,
          events: chat.workspaceEvents,
          appearance: appearance,
          connectionBuilder: (_) => const SizedBox(),
        ),
      ),
    );
    await tester.enterText(find.byType(TextField), '还没写完');

    await tester.tap(
      find.descendant(
        of: find.byType(NavigationBar),
        matching: find.text('日程'),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.byTooltip('周视图').hitTestable(), findsOneWidget);
    expect(find.text('取快递'), findsOneWidget);
    // 列表显示安排时间，日历上同一天标记安排。
    expect(find.textContaining('安排'), findsWidgets);
    expect(find.byIcon(Icons.event), findsWidgets);

    await tester.tap(
      find.descendant(
        of: find.byType(NavigationBar),
        matching: find.text('聊天'),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('还没写完'), findsOneWidget);

    tester.view.physicalSize = const Size(1280, 800);
    await tester.pumpAndSettle();
    await tester.tap(
      find.descendant(
        of: find.byType(NavigationRail),
        matching: find.text('日程'),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.byTooltip('下个月').hitTestable(), findsOneWidget);
    expect(find.text('取快递').hitTestable(), findsOneWidget);
  });

  testWidgets('the receipt card opens the same agenda item', (tester) async {
    tester.view.physicalSize = const Size(390, 780);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final api = AgendaTestApi()
      ..items = [
        {
          'id': 'item',
          'title': '取快递',
          'notes': '放在前台',
          'schedule': {'type': 'date', 'start': '2026-03-08'},
          'due': null,
          'pinnedAt': null,
          'completedAt': null,
          'createdAt': '2026-03-01T00:00:00Z',
          'updatedAt': '2026-03-01T00:00:00Z',
          'reminders': <Json>[],
        },
      ];
    final chat = ChatController(api, () => api)..synchronized = true;
    chat.active.revision = 'revision';
    chat.active.dirty = false;
    chat.active.history = [
      ChatMessage('message', 'assistant', '取快递已经记下了'),
      ChatMessage(
        'notification',
        'assistant',
        '事项已保存',
        agendaReceipt: const AgendaReceipt(
          id: 'receipt',
          itemId: 'item',
          title: '取快递',
          kind: 'item_created',
          when: '2026-03-08',
          timeZone: 'Asia/Shanghai',
        ),
      ),
    ];
    final appearance = AppearanceSettings(
      readPalette: () async => null,
      writePalette: (_) async {},
    );
    addTearDown(chat.dispose);
    addTearDown(appearance.dispose);
    await tester.pumpWidget(
      MaterialApp(
        home: WorkspacePage(
          chat: chat,
          api: chat.api,
          events: chat.workspaceEvents,
          appearance: appearance,
          connectionBuilder: (_) => const SizedBox(),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('取快递已经记下了'), findsOneWidget);
    expect(find.text('事项已保存'), findsNothing);
    expect(find.text('已创建事项'), findsOneWidget);
    expect(find.text('查看事项'), findsOneWidget);

    await tester.tap(find.text('查看事项'));
    await tester.pumpAndSettle();

    // 卡片跳到日程里的同一个事项。
    expect(find.widgetWithText(AppBar, '事项详情'), findsOneWidget);
    expect(find.widgetWithText(TextField, '取快递'), findsOneWidget);
    await tester.pageBack();
    await tester.pumpAndSettle();
    expect(find.text('取快递已经记下了'), findsOneWidget);
    expect(
      tester.widget<NavigationBar>(find.byType(NavigationBar)).selectedIndex,
      0,
    );
  });

  testWidgets(
    'reminder editing preserves relative rules and supports dismissal',
    (tester) async {
      tester.view.physicalSize = const Size(780, 950);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final year = DateTime.now().year + 1;
      final api = AgendaTestApi()
        ..items = [
          {
            'id': 'item',
            'title': '交报告',
            'due': {'type': 'time', 'value': '$year-12-01T10:00:00Z'},
            'reminders': [
              {
                'id': 'relative',
                'kind': 'before_due',
                'offsetMinutes': 30,
                'fireAt': '$year-12-01T09:30:00Z',
                'status': 'pending',
              },
              {
                'id': 'absolute',
                'kind': 'absolute',
                'fireAt': '$year-12-01T09:00:00Z',
                'status': 'pending',
              },
            ],
          },
        ];
      final agenda = AgendaController(
        client: AgendaClient(api),
        events: const Stream.empty(),
      );
      addTearDown(agenda.dispose);
      await tester.pumpWidget(
        MaterialApp(
          home: AgendaItemPage(agenda: agenda, itemId: 'item'),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.byTooltip('取消提醒'), findsNWidgets(2));
      final edit = find.byTooltip('修改提醒');
      expect(edit, findsOneWidget);
      await tester.tap(edit);
      await tester.pumpAndSettle();
      await tester.tap(find.text('OK'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Cancel'));
      await tester.pumpAndSettle();

      expect(api.agendaWrites, isEmpty);
      await tester.pumpWidget(const SizedBox());
    },
  );

  testWidgets('phone agenda leaves room for search when the keyboard opens', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    tester.platformDispatcher.textScaleFactorTestValue = 1.7;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    addTearDown(tester.view.resetViewInsets);
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    final api = AgendaTestApi()..items = [agendaItem('item', '取快递')];
    final chat = ChatController(api, () => api)..synchronized = true;
    final appearance = AppearanceSettings(
      readPalette: () async => null,
      writePalette: (_) async {},
    );
    addTearDown(chat.dispose);
    addTearDown(appearance.dispose);
    await tester.pumpWidget(
      MaterialApp(
        theme: museTheme(MusePalette.indigo.colors(Brightness.light)),
        home: WorkspacePage(
          chat: chat,
          api: chat.api,
          events: chat.workspaceEvents,
          appearance: appearance,
          connectionBuilder: (_) => const SizedBox(),
        ),
      ),
    );
    await tester.tap(find.text('日程'));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('agenda-calendar')), findsOneWidget);
    final newItem = find.widgetWithText(FloatingActionButton, '新建事项');
    expect(newItem.hitTestable(), findsOneWidget);
    expect(tester.getSize(newItem).height, greaterThanOrEqualTo(48));
    final listBounds = tester.getRect(
      find.byWidgetPredicate(
        (widget) =>
            widget is SingleChildScrollView && widget.key is PageStorageKey,
      ),
    );
    expect(
      listBounds.bottom,
      closeTo(tester.getTopLeft(find.byType(NavigationBar)).dy, 1),
    );

    await tester.tap(find.byTooltip('搜索事项'));
    await tester.pumpAndSettle();
    tester.view.viewInsets = const FakeViewPadding(bottom: 320);
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('agenda-calendar')), findsNothing);
    expect(newItem, findsNothing);
    expect(find.byType(SearchBar), findsOneWidget);
    expect(find.text('取快递').hitTestable(), findsOneWidget);
    await tester.enterText(find.byType(TextField), '快递');
    await tester.tap(find.byTooltip('应用搜索'));
    tester.view.resetViewInsets();
    await tester.pumpAndSettle();
    expect(api.agendaQueries.any((query) => query?['q'] == '快递'), isTrue);
    expect(find.byKey(const Key('agenda-calendar')), findsNothing);
    expect(newItem, findsNothing);
    await tester.tap(find.byTooltip('关闭搜索'));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('agenda-calendar')), findsOneWidget);
    expect(newItem.hitTestable(), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('a missing item shows a retry instead of a blank edit form', (
    tester,
  ) async {
    final api = AgendaTestApi();
    final agenda = AgendaController(
      client: AgendaClient(api),
      events: const Stream.empty(),
    );
    addTearDown(agenda.dispose);
    await tester.pumpWidget(
      MaterialApp(
        home: AgendaItemPage(agenda: agenda, itemId: 'item'),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('事项不存在或已被删除'), findsOneWidget);
    expect(find.byType(TextField), findsNothing);
    expect(find.text('保存'), findsNothing);
    expect(agenda.notice, isNull);
    api.items = [agendaItem('item', '交报告')];
    await tester.tap(find.text('重试'));
    await tester.pumpAndSettle();
    expect(find.text('交报告'), findsOneWidget);
    expect(find.text('保存').hitTestable(), findsOneWidget);
  });

  testWidgets(
    'wide agenda defaults to month and remembers a manually chosen view',
    (tester) async {
      // TB300FU 横屏：1280x800 物理像素，密度 213，约 962x601 dp。
      tester.view.physicalSize = const Size(962, 601);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final api = AgendaTestApi()
        ..items = [
          agendaItem('item', '取快递', schedule: _today()),
          for (var index = 0; index < 12; index++)
            agendaItem('item-$index', '待办 $index', schedule: _today()),
        ];
      final chat = ChatController(api, () => api)..synchronized = true;
      chat.active.revision = 'revision';
      chat.active.dirty = false;
      final appearance = AppearanceSettings(
        readPalette: () async => null,
        writePalette: (_) async {},
      );
      addTearDown(chat.dispose);
      addTearDown(appearance.dispose);
      await tester.pumpWidget(
        MaterialApp(
          home: WorkspacePage(
            chat: chat,
            api: chat.api,
            events: chat.workspaceEvents,
            appearance: appearance,
            connectionBuilder: (_) => const SizedBox(),
          ),
        ),
      );
      await tester.pumpAndSettle();

      await tester.tap(
        find.descendant(
          of: find.byType(NavigationRail),
          matching: find.text('日程'),
        ),
      );
      await tester.pumpAndSettle();

      final calendarTitle = find.byTooltip('下个月');
      final firstItem = find.text('取快递');
      expect(calendarTitle, findsOneWidget);
      expect(firstItem, findsOneWidget);
      final selectedDay = DateTime.parse(_today());
      final monthRange = AgendaView.month.rangeFor(selectedDay);
      expect(api.agendaQueries.single, {
        'status': 'all',
        'from': formatAgendaDate(monthRange.start),
        'to': formatAgendaDate(monthRange.end),
      });

      // 月历在左栏，事项列表在右栏。
      expect(
        tester.getTopLeft(calendarTitle).dx,
        lessThan(tester.getTopLeft(firstItem).dx),
      );
      // 事项行和当月日期都在可视范围内。
      expect(firstItem.hitTestable(), findsOneWidget);
      final today = find.byKey(ValueKey('agenda-day-${_today()}'));
      expect(today.hitTestable(), findsOneWidget);
      expect(tester.getSize(today).width, greaterThanOrEqualTo(48));
      expect(tester.getSize(today).height, greaterThanOrEqualTo(48));

      // 列表独立滚动，左侧月历不动。
      await tester.drag(firstItem, const Offset(0, -400));
      await tester.pumpAndSettle();
      expect(firstItem.hitTestable(), findsNothing);
      expect(calendarTitle.hitTestable(), findsOneWidget);
      expect(
        find.byKey(ValueKey('agenda-day-${_today()}')).hitTestable(),
        findsOneWidget,
      );

      // 全局搜索不受左侧日历和日期范围限制。
      await tester.tap(find.byTooltip('搜索事项'));
      await tester.pumpAndSettle();
      final search = find.byType(TextField);
      expect(search, findsOneWidget);
      expect(find.byKey(const Key('agenda-calendar')), findsNothing);
      expect(api.agendaQueries.last?['from'], isNull);

      // 竖屏宽窗口不分栏，保持单列。
      await tester.tap(find.byTooltip('关闭搜索'));
      await tester.pumpAndSettle();
      tester.view.physicalSize = const Size(800, 1200);
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('agenda-pane-divider')), findsNothing);
      expect(
        tester.getTopLeft(find.byTooltip('下一周')).dy,
        lessThan(tester.getTopLeft(find.text('未完成')).dy),
      );
      await tester.tap(find.byTooltip('日视图'));
      await tester.pumpAndSettle();
      await tester.tap(find.byTooltip('下一天'));
      await tester.pumpAndSettle();
      final tomorrow = shiftAgendaDay(selectedDay, 1);
      final reads = api.agendaQueries.length;
      tester.view.physicalSize = const Size(962, 601);
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('agenda-pane-divider')), findsOneWidget);
      expect(find.byTooltip('下一天').hitTestable(), findsOneWidget);
      expect(
        find.text('${tomorrow.year}年${tomorrow.month}月${tomorrow.day}日'),
        findsOneWidget,
      );
      expect(api.agendaQueries, hasLength(reads));
    },
  );

  testWidgets(
    'wide landscape keeps the item detail actions reachable and the phone layout intact',
    (tester) async {
      tester.view.physicalSize = const Size(962, 601);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final api = AgendaTestApi()
        ..items = [
          agendaItem('item', '交报告', notes: '写完再发', schedule: '2026-12-01'),
        ];
      final agenda = AgendaController(
        client: AgendaClient(api),
        events: const Stream.empty(),
      );
      addTearDown(agenda.dispose);
      await tester.pumpWidget(
        MaterialApp(
          home: AgendaItemPage(agenda: agenda, itemId: 'item'),
        ),
      );
      await tester.pumpAndSettle();

      final title = find.widgetWithText(TextField, '标题');
      final schedule = find.text('安排时间');
      expect(title, findsOneWidget);
      expect(schedule, findsOneWidget);
      expect(find.byKey(const Key('agenda-item-pane-divider')), findsOneWidget);
      // 宽横屏下标题在左，时间设置在右。
      expect(
        tester.getTopLeft(title).dx,
        lessThan(tester.getTopLeft(schedule).dx),
      );
      // 保存与标记完成固定在底部，不用滚动就能点到。
      expect(find.text('保存').hitTestable(), findsOneWidget);
      expect(find.text('标记完成').hitTestable(), findsOneWidget);

      // 完成动作照旧写回服务端。
      await tester.tap(find.text('标记完成'));
      await tester.pumpAndSettle();
      expect(api.agendaWrites, hasLength(1));
      expect(api.agendaWrites.first.$1, '/api/agenda/items/item');
      expect(api.agendaWrites.first.$2?['completed'], isTrue);
      expect(find.text('重新打开'), findsOneWidget);

      // 竖屏恢复单列表单，弹出键盘也能从底部保存。
      addTearDown(tester.view.resetViewInsets);
      tester.view.physicalSize = const Size(390, 780);
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('agenda-item-pane-divider')), findsNothing);
      expect(
        tester.getTopLeft(title).dy,
        lessThan(tester.getTopLeft(schedule).dy),
      );
      await tester.tap(title);
      tester.view.viewInsets = const FakeViewPadding(bottom: 300);
      await tester.pumpAndSettle();
      expect(find.text('保存').hitTestable(), findsOneWidget);
      expect(find.text('重新打开').hitTestable(), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );
}
