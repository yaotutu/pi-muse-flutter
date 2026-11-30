import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:pi_muse_flutter/src/app/workspace_page.dart';
import 'package:pi_muse_flutter/src/features/agenda/agenda.dart';
import 'package:pi_muse_flutter/src/features/appearance/appearance.dart';
import 'package:pi_muse_flutter/src/features/chat/chat_controller.dart';
import 'package:pi_muse_flutter/src/features/chat/chat_transcript.dart';
import 'package:pi_muse_flutter/src/network/api.dart';

import '../support/agenda_test_api.dart';

/// 记录事项读取请求的日程替身。
class _AgendaApi extends AgendaTestApi {
  final itemReads = <String>[];
  final healthReads = <String>[];
  static const healthRecord = {
    'id': 'record-1',
    'kind': 'water',
    'version': 1,
    'title': '下午补水',
    'occurredAt': '2026-11-30T12:00:00Z',
    'details': {'volumeMl': 350},
  };

  @override
  Future<Json> get(String path, {Map<String, String>? query}) async {
    if (path.startsWith('/api/agenda/items/')) itemReads.add(path);
    if (path == '/api/health/profile') return {};
    if (path == '/api/health/records') {
      return {
        'records': [healthRecord],
      };
    }
    if (path == '/api/health/records/record-1') {
      healthReads.add(path);
      return healthRecord;
    }
    return super.get(path, query: query);
  }
}

Json _item(String id, String title, {bool completed = false}) => {
  'id': id,
  'title': title,
  'notes': null,
  'schedule': null,
  'due': null,
  'pinnedAt': null,
  'completedAt': completed ? '2026-03-01T00:00:00Z' : null,
  'createdAt': '2026-01-01T00:00:00Z',
  'updatedAt': '2026-01-01T00:00:00Z',
  'reminders': const <Json>[],
};

BusinessRef _ref(String id, {String text = '买牛奶'}) => BusinessRef.tryParse({
  'kind': 'agenda_item',
  'id': id,
  'text': text,
  'start': 0,
  'end': text.length,
})!;

void main() {
  late _AgendaApi api;
  late ChatController chat;
  late AppearanceSettings appearance;

  setUp(() {
    api = _AgendaApi()
      ..items = [
        _item('item-other', '买牛奶'),
        {
          ..._item('item-1', '买牛奶', completed: true),
          'notes': '低脂牛奶两瓶',
          'schedule': {'type': 'date', 'start': '2026-03-01'},
        },
      ];
    chat = ChatController(api, () => api)..synchronized = true;
    chat.active.revision = 'revision';
    chat.active.dirty = false;
    chat.active.history = [
      for (var index = 0; index < 27; index++)
        ChatMessage('message-$index', 'user', '消息 $index'),
      ChatMessage('reply', 'assistant', '买牛奶', businessRefs: [_ref('item-1')]),
      // 引用后面还有几条消息，滚动后引用仍在视野里。
      ChatMessage('message-27', 'user', '消息 27'),
      ChatMessage('message-28', 'user', '消息 28'),
    ];
    appearance = AppearanceSettings(
      readPalette: () async => null,
      writePalette: (_) async {},
    );
  });

  tearDown(() {
    chat.dispose();
    appearance.dispose();
  });

  Future<void> pumpWorkspace(
    WidgetTester tester, {
    Size size = const Size(390, 700),
    double textScale = 1,
  }) async {
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpWidget(
      MaterialApp(
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(
            context,
          ).copyWith(textScaler: TextScaler.linear(textScale)),
          child: child!,
        ),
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
  }

  testWidgets('health navigation and chat reference open the same record', (
    tester,
  ) async {
    chat.active.history = [
      ChatMessage('agenda', 'assistant', '买牛奶', businessRefs: [_ref('item-1')]),
      ChatMessage(
        'reply',
        'assistant',
        '饮水记录',
        businessRefs: [
          BusinessRef.tryParse({
            'kind': 'health_record',
            'id': 'record-1',
            'text': '饮水记录',
            'start': 0,
            'end': 4,
          })!,
        ],
      ),
    ];
    await pumpWorkspace(tester);
    await tester.tap(find.text('买牛奶'));
    await tester.pumpAndSettle();
    final agendaDialog = tester.getRect(find.byType(Dialog));
    final agendaDetails = tester.getRect(
      find.widgetWithText(FilledButton, '查看详情'),
    );
    await tester.tap(find.text('关闭'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('饮水记录'));
    await tester.pumpAndSettle();
    expect(find.text('健康记录预览'), findsOneWidget);
    expect(tester.getRect(find.byType(Dialog)), agendaDialog);
    expect(
      tester.getRect(find.widgetWithText(FilledButton, '查看详情')),
      agendaDetails,
    );
    expect(find.text('350 mL'), findsOneWidget);
    expect(find.text('健康记录详情'), findsNothing);
    await tester.tap(find.text('关闭'));
    await tester.pumpAndSettle();
    expect(find.text('健康记录预览'), findsNothing);
    expect(find.text('饮水记录'), findsOneWidget);
    await tester.tap(find.text('饮水记录'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('查看详情'));
    await tester.pumpAndSettle();
    expect(find.text('健康记录详情'), findsOneWidget);
    expect(find.text('350'), findsOneWidget);
    await tester.pageBack();
    await tester.pumpAndSettle();
    expect(find.text('饮水记录'), findsOneWidget);
    await tester.tap(find.text('健康'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('下午补水'));
    await tester.pumpAndSettle();
    expect(find.text('350'), findsOneWidget);
    // 两次预览和两个详情入口都回读同一个记录 ID。
    expect(api.healthReads, List.filled(4, '/api/health/records/record-1'));
  });

  testWidgets('the reference previews and opens the exact item on demand', (
    tester,
  ) async {
    await pumpWorkspace(tester);

    await tester.tap(find.text('买牛奶'));
    await tester.pumpAndSettle();

    expect(find.text('日程预览'), findsOneWidget);
    expect(find.byType(AgendaItemPage), findsNothing);
    expect(find.text('已完成'), findsOneWidget);
    expect(find.text('低脂牛奶两瓶'), findsOneWidget);
    expect(find.textContaining('安排：'), findsOneWidget);
    expect(api.itemReads, ['/api/agenda/items/item-1']);

    await tester.tap(find.text('查看详情'));
    await tester.pumpAndSettle();

    expect(find.text('日程预览'), findsNothing);
    expect(find.byType(AgendaItemPage), findsOneWidget);
    expect(api.itemReads, List.filled(2, '/api/agenda/items/item-1'));
    expect(api.agendaWrites, isEmpty);
    expect(
      find.descendant(
        of: find.byType(AgendaItemPage),
        matching: find.text('买牛奶'),
      ),
      findsOneWidget,
    );
    expect(find.text('重新打开'), findsOneWidget);
  });

  testWidgets('closing the preview and returning from detail retain scroll', (
    tester,
  ) async {
    await pumpWorkspace(tester);

    final scrollable = find
        .descendant(
          of: find.byType(ChatTranscript),
          matching: find.byType(Scrollable),
        )
        .first;
    final position = tester.state<ScrollableState>(scrollable).position;
    position.jumpTo(200);
    await tester.pumpAndSettle();

    await tester.tap(find.text('买牛奶'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('关闭'));
    await tester.pumpAndSettle();

    expect(find.byType(AgendaItemPage), findsNothing);
    expect(find.text('日程预览'), findsNothing);
    expect(position.pixels, closeTo(200, 1));

    await tester.tap(find.text('买牛奶'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('查看详情'));
    await tester.pumpAndSettle();
    expect(find.byType(AgendaItemPage), findsOneWidget);

    await tester.pageBack();
    await tester.pumpAndSettle();

    expect(find.byType(AgendaItemPage), findsNothing);
    expect(find.text('买牛奶'), findsOneWidget);
    expect(tester.state<ScrollableState>(scrollable).position, same(position));
    expect(position.pixels, closeTo(200, 1));
  });

  for (final size in [const Size(320, 480), const Size(962, 601)]) {
    testWidgets('agenda previews have stable geometry at $size', (
      tester,
    ) async {
      const longLabel = '内容较多的事项';
      api.items = [
        _item('short', '短'),
        {
          ..._item('long', List.filled(5, '标题较长的事项').join()),
          'schedule': {'type': 'date', 'start': '2026-03-01'},
          'due': {'type': 'date', 'value': '2026-03-02'},
          'notes': List.filled(8, '这是一条长备注。').join(),
        },
      ];
      chat.active.history = [
        ChatMessage(
          'short',
          'assistant',
          '短',
          businessRefs: [_ref('short', text: '短')],
        ),
        ChatMessage(
          'long',
          'assistant',
          longLabel,
          businessRefs: [_ref('long', text: longLabel)],
        ),
      ];
      final narrow = size.width < 400;
      await pumpWorkspace(tester, size: size, textScale: narrow ? 1.7 : 1);

      final dialog = find.byType(Dialog);
      final card = find.descendant(
        of: dialog,
        matching: find.byWidgetPredicate(
          (widget) => widget is Material && widget.type == MaterialType.card,
        ),
      );
      final details = find.widgetWithText(FilledButton, '查看详情');
      await tester.ensureVisible(find.text('短'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('短'));
      await tester.pumpAndSettle();
      final shortRect = tester.getRect(card);
      final detailsRect = tester.getRect(details);
      await tester.tap(find.text('关闭'));
      await tester.pumpAndSettle();

      await tester.ensureVisible(find.text(longLabel));
      await tester.pumpAndSettle();
      await tester.tap(find.text(longLabel));
      await tester.pumpAndSettle();
      expect(tester.getRect(card), shortRect);
      expect(tester.getRect(details), detailsRect);
      expect(tester.takeException(), isNull);

      if (narrow) {
        final scrollable = find.descendant(
          of: dialog,
          matching: find.byType(Scrollable),
        );
        final position = tester.state<ScrollableState>(scrollable).position;
        expect(position.maxScrollExtent, greaterThan(0));
        position.jumpTo(position.maxScrollExtent);
        await tester.pumpAndSettle();
        expect(tester.getRect(details), detailsRect);
        expect(find.text('查看详情').hitTestable(), findsOneWidget);
      }
    });
  }

  testWidgets('a failed preview can retry without opening details', (
    tester,
  ) async {
    chat.active.history = [
      ChatMessage(
        'reply',
        'assistant',
        '买牛奶',
        businessRefs: [_ref('item-missing')],
      ),
    ];
    await pumpWorkspace(tester);

    await tester.tap(find.text('买牛奶'));
    await tester.pumpAndSettle();

    expect(find.text('日程预览'), findsOneWidget);
    expect(find.text('事项不存在或已被删除'), findsOneWidget);
    expect(find.text('查看详情'), findsNothing);

    api.items = [_item('item-missing', '买牛奶')];
    await tester.tap(find.text('重试'));
    await tester.pumpAndSettle();

    expect(find.byType(AgendaItemPage), findsNothing);
    expect(find.text('待完成'), findsOneWidget);
    expect(find.text('查看详情'), findsOneWidget);
    expect(api.itemReads, List.filled(2, '/api/agenda/items/item-missing'));
    expect(api.agendaWrites, isEmpty);
  });
}
