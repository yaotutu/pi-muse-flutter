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
    final revision = notice['revision'] as int;
    return {
      'notifications': [if (int.parse(cursor) < revision) notice],
      'cursor': revision,
      'hasMore': false,
    };
  }

  @override
  Future<Json> post(String path, [Json? body]) async {
    reads.add(path);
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
}
