import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:pi_muse_flutter/src/features/memory/memory_page.dart';
import 'package:pi_muse_flutter/src/network/api.dart';

class _Api extends MuseApi {
  _Api() : super(Uri.parse('https://muse.example'));

  Json memory = {
    'id': 'one',
    'text': '旧记忆',
    'updatedAt': '2026-12-01T12:00:00Z',
  };
  final writes = <Json>[];

  @override
  Future<Json> get(String path, {Map<String, String>? query}) async =>
      switch (path) {
        '/api/dream' => {'pending': []},
        '/api/memories/one' => memory,
        _ => {
          'memories': [memory],
        },
      };

  @override
  Future<Json> patch(String path, Json body) async {
    writes.add(body);
    if (body['expectedVersion']['text'] != memory['text']) {
      throw const ApiException(409, code: 'MEMORY_VERSION_CONFLICT');
    }
    return memory = {...memory, 'text': body['text']};
  }
}

void main() {
  testWidgets('conflict preserves the draft until latest memory is reviewed', (
    tester,
  ) async {
    final api = _Api();
    addTearDown(api.close);
    await tester.pumpWidget(MaterialApp(home: MemoryPage(api: api)));
    await tester.pumpAndSettle();
    await tester.tap(find.text('旧记忆'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField).last, '本机草稿');
    api.memory = {
      ...api.memory,
      'text': 'Web 最新记忆',
      'updatedAt': '2026-12-01T12:01:00Z',
    };
    await tester.tap(find.text('保存'));
    await tester.pumpAndSettle();
    expect(find.text('本机草稿'), findsOneWidget);
    expect(find.text('Web 最新记忆'), findsOneWidget);
    expect(
      tester
          .widget<FilledButton>(find.widgetWithText(FilledButton, '保存'))
          .onPressed,
      isNull,
    );
    await tester.tap(find.text('已核对，保留草稿'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('保存'));
    await tester.pumpAndSettle();
    expect(api.writes.last['expectedVersion']['text'], 'Web 最新记忆');
    expect(find.text('本机草稿'), findsOneWidget);
  });
}
