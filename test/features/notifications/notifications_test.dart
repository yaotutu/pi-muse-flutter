import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:pi_muse_flutter/src/features/notifications/notifications.dart';
import 'package:pi_muse_flutter/src/network/api.dart';
import 'package:pi_muse_flutter/src/shared/workspace_events.dart';

class _Api extends MuseApi {
  _Api() : super(Uri.parse('https://muse.example'));

  final cursors = <String>[];
  final reads = <String>[];
  Json? incoming;
  Completer<void>? writeGate;
  Json notice = {
    'id': 'notice',
    'revision': 1,
    'occurredAt': '2026-12-01T08:00:00Z',
    'title': '到点提醒',
    'readAt': null,
    'target': {'kind': 'agenda_item', 'itemId': 'item'},
  };

  @override
  Future<Json> get(String path, {Map<String, String>? query}) async {
    expect(path, '/api/notifications');
    final cursor = query!['after']!;
    cursors.add(cursor);
    final rows = [notice, ?incoming];
    final revision = rows
        .map((row) => row['revision'] as int)
        .reduce((a, b) => a > b ? a : b);
    return {
      'notifications': rows
          .where((row) => (row['revision'] as int) > int.parse(cursor))
          .toList(),
      'cursor': revision,
      'hasMore': false,
    };
  }

  @override
  Future<Json> post(String path, [Json? body]) async {
    reads.add(path);
    await writeGate?.future;
    notice = {...notice, 'revision': 2, 'readAt': '2026-12-01T08:01:00Z'};
    return notice;
  }
}

void main() {
  testWidgets(
    'notification opens the agenda target and marks only that item read',
    (tester) async {
      final api = _Api();
      final events = StreamController<WorkspaceEvent>();
      final opened = <String>[];
      addTearDown(api.close);
      addTearDown(events.close);
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: NotificationsButton(
              api: api,
              events: events.stream,
              onOpenAgenda: (id, _) => opened.add(id),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.byTooltip('通知'));
      await tester.pumpAndSettle();
      expect(api.reads, isEmpty);
      expect(api.cursors, ['0', '1']);
      await tester.tap(find.text('到点提醒'));
      await tester.pumpAndSettle();
      expect(opened, ['item']);
      expect(api.reads, ['/api/notifications/notice/read']);
      expect(tester.widget<Badge>(find.byType(Badge)).isLabelVisible, isFalse);
    },
  );
  testWidgets('preview stays unread and bulk read excludes incoming notices', (
    tester,
  ) async {
    final api = _Api();
    api.notice['body'] = '原始提醒正文';
    final events = StreamController<WorkspaceEvent>();
    addTearDown(api.close);
    addTearDown(events.close);
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: NotificationsButton(
            api: api,
            events: events.stream,
            onOpenAgenda: (_, _) => fail('unexpected navigation'),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('通知'));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('展开预览'));
    await tester.pumpAndSettle();
    expect(tester.widget<Text>(find.text('原始提醒正文')).maxLines, isNull);
    expect(api.reads, isEmpty);
    await tester.tap(find.text('未读'));
    await tester.pumpAndSettle();
    api.writeGate = Completer<void>();
    await tester.tap(find.text('全部标为已读'));
    await tester.pump();
    api.incoming = {...api.notice, 'id': 'new', 'title': '新通知', 'revision': 3};
    events.add((name: 'notification_updated', data: {'id': 'new'}));
    await tester.pump();
    api.writeGate!.complete();
    await tester.pumpAndSettle();
    expect(api.reads, ['/api/notifications/notice/read']);
    expect(find.text('到点提醒'), findsNothing);
    expect(find.text('新通知'), findsOneWidget);
    await tester.tap(find.text('全部'));
    await tester.pumpAndSettle();
    expect(find.text('到点提醒'), findsOneWidget);
  });
}
