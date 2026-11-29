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

  @override
  Future<Json> get(String path, {Map<String, String>? query}) async {
    if (path.startsWith('/api/agenda/items/')) itemReads.add(path);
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

BusinessRef _ref(String id) => BusinessRef.tryParse({
  'kind': 'agenda_item',
  'id': id,
  'text': '买牛奶',
  'start': 0,
  'end': 3,
})!;

void main() {
  late _AgendaApi api;
  late ChatController chat;
  late AppearanceSettings appearance;

  setUp(() {
    api = _AgendaApi()
      ..items = [_item('item-1', '买牛奶', completed: true)];
    chat = ChatController(api, () => api)..synchronized = true;
    chat.active.revision = 'revision';
    chat.active.dirty = false;
    chat.active.history = [
      for (var index = 0; index < 27; index++)
        ChatMessage('message-$index', 'user', '消息 $index'),
      ChatMessage(
        'reply',
        'assistant',
        '买牛奶',
        businessRefs: [_ref('item-1')],
      ),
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

  Future<void> pumpWorkspace(WidgetTester tester) async {
    tester.view.physicalSize = const Size(390, 700);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpWidget(
      MaterialApp(
        home: WorkspacePage(
          chat: chat,
          appearance: appearance,
          connectionBuilder: (_) => const SizedBox(),
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  testWidgets('the chat reference opens the item of the exact id', (
    tester,
  ) async {
    await pumpWorkspace(tester);

    await tester.tap(find.text('买牛奶'));
    await tester.pumpAndSettle();

    expect(find.byType(AgendaItemPage), findsOneWidget);
    // 按引用里的 ID 读取，已完成的事项也能打开。
    expect(api.itemReads, ['/api/agenda/items/item-1']);
    expect(
      find.descendant(
        of: find.byType(AgendaItemPage),
        matching: find.text('买牛奶'),
      ),
      findsOneWidget,
    );
    expect(find.text('重新打开'), findsOneWidget);
  });

  testWidgets('going back returns to the chat at the same position', (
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
    expect(find.byType(AgendaItemPage), findsOneWidget);

    await tester.pageBack();
    await tester.pumpAndSettle();

    expect(find.byType(AgendaItemPage), findsNothing);
    expect(find.text('买牛奶'), findsOneWidget);
    expect(
      tester.state<ScrollableState>(scrollable).position,
      same(position),
    );
    expect(position.pixels, closeTo(200, 1));
  });

  testWidgets('a missing record shows a clear outcome', (tester) async {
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

    expect(find.byType(AgendaItemPage), findsOneWidget);
    expect(find.text('事项不存在或已被删除'), findsOneWidget);
  });
}
