import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:pi_muse_flutter/src/features/memory/memory_page.dart';
import 'package:pi_muse_flutter/src/network/api.dart';

class _Api extends MuseApi {
  _Api() : super(Uri.parse('https://muse.example'));

  final actions = <String>[];
  bool stale = true;
  final pending = <Json>[
    {
      'id': 'suggestion',
      'text': '整理后完整内容',
      'suggestedTarget': 'memory',
      'memoryChange': {
        'op': 'edit',
        'id': 'memory',
        'expectedVersion': {
          'text': '原记忆完整内容',
          'updatedAt': '2026-12-01T12:00:00Z',
        },
      },
    },
  ];

  @override
  Future<Json> get(String path, {Map<String, String>? query}) async =>
      path == '/api/dream' ? {'pending': pending.toList()} : {'memories': []};

  @override
  Future<Json> post(String path, [Json? body]) async {
    expect(path, '/api/dream/pending/suggestion');
    actions.add(body!['action'] as String);
    if (actions.last == 'apply' && stale) {
      throw const ApiException(409, code: 'stale_memory');
    }
    pending.clear();
    return {'pending': []};
  }
}

void main() {
  testWidgets('delete suggestion uses a dialog and keeps stale memory', (
    tester,
  ) async {
    final api = _Api();
    (api.pending.single['memoryChange'] as Json)['op'] = 'delete';
    addTearDown(api.close);
    await tester.pumpWidget(MaterialApp(home: MemoryPage(api: api)));
    await tester.pumpAndSettle();
    await tester.tap(find.text('整理建议'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('删除记忆'));
    await tester.pumpAndSettle();
    expect(find.byType(AlertDialog), findsOneWidget);
    expect(find.text('原记忆完整内容'), findsOneWidget);
    await tester.tap(find.text('取消'));
    await tester.pumpAndSettle();
    expect(api.actions, isEmpty);
    await tester.tap(find.text('删除记忆'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('删除'));
    await tester.pumpAndSettle();
    expect(find.text('原记忆已被修改或删除，这条建议已失效。'), findsOneWidget);
    expect(
      tester
          .widget<FilledButton>(find.widgetWithText(FilledButton, '删除'))
          .onPressed,
      isNull,
    );
    await tester.tap(find.text('忽略建议'));
    await tester.pumpAndSettle();
    expect(api.actions, ['apply', 'dismiss']);
    expect(find.byType(AlertDialog), findsNothing);
    expect(find.text('暂无待处理建议'), findsOneWidget);
  });

  testWidgets('adopting a suggestion removes it from the review queue', (
    tester,
  ) async {
    final api = _Api()..stale = false;
    addTearDown(api.close);
    await tester.pumpWidget(MaterialApp(home: MemoryPage(api: api)));
    await tester.pumpAndSettle();
    await tester.tap(find.text('整理建议'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('修改记忆'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('采纳'));
    await tester.pumpAndSettle();
    expect(api.actions, ['apply']);
    expect(find.text('暂无待处理建议'), findsOneWidget);
  });

  testWidgets(
    'stale Dream suggestion shows full preview and can be dismissed',
    (tester) async {
      final api = _Api();
      addTearDown(api.close);
      await tester.pumpWidget(MaterialApp(home: MemoryPage(api: api)));
      await tester.pumpAndSettle();
      expect(find.widgetWithText(Badge, '1'), findsOneWidget);
      await tester.tap(find.text('整理建议'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('修改记忆'));
      await tester.pumpAndSettle();
      expect(find.text('原记忆完整内容'), findsOneWidget);
      expect(find.text('整理后完整内容'), findsOneWidget);
      expect(api.actions, isEmpty);
      await tester.tap(find.text('采纳'));
      await tester.pumpAndSettle();
      expect(find.text('原记忆已被修改或删除，这条建议已失效。'), findsOneWidget);
      expect(
        tester
            .widget<FilledButton>(find.widgetWithText(FilledButton, '采纳'))
            .onPressed,
        isNull,
      );
      await tester.tap(find.text('忽略'));
      await tester.pumpAndSettle();
      expect(api.actions, ['apply', 'dismiss']);
      expect(find.text('暂无待处理建议'), findsOneWidget);
      await tester.pageBack();
      await tester.pumpAndSettle();
      expect(find.byType(Badge), findsNothing);
    },
  );
}
