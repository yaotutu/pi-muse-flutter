import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:pi_muse_flutter/src/features/health/health_client.dart';
import 'package:pi_muse_flutter/src/features/health/health_page.dart';
import 'package:pi_muse_flutter/src/features/health/health_store.dart';
import 'package:pi_muse_flutter/src/network/api.dart';
import 'package:pi_muse_flutter/src/shared/workspace_events.dart';

const _profile = '/api/health/profile';
const _records = '/api/health/records';

class _HealthApi extends MuseApi {
  _HealthApi() : super(Uri.parse('http://localhost'));

  final profile = <String, dynamic>{'heightCm': 170};
  Json? profilePatch;
  Json? latest;
  final related = <Json>[];
  String? filter;
  int creates = 0;
  int listReads = 0;
  bool conflict = false;
  Completer<void>? pendingDelete;
  bool uncertain = false;
  bool readsFail = false;

  @override
  Future<Json> get(String path, {Map<String, String>? query}) async {
    if (path == _profile) return {...profile};
    if (path == _records) {
      listReads++;
      filter = query?['kind'];
      if (readsFail) throw const ApiException(502);
      final record = latest;
      return {
        'records': [
          ...related.where(
            (record) => filter == null || record['kind'] == filter,
          ),
          if (record != null && (filter == null || record['kind'] == filter))
            record,
        ],
      };
    }
    if (path == '$_records/id' && latest != null) return latest!;
    throw const ApiException(404);
  }

  @override
  Future<Json> post(String path, [Json? body]) async {
    expect(path, _records);
    creates++;
    latest = {'id': 'id', 'version': 1, ...body!};
    if (uncertain) throw const ApiException(408);
    return latest!;
  }

  @override
  Future<Json> patch(String path, Json body) async {
    if (path == _profile) {
      profilePatch = body;
      for (final entry in body.entries) {
        if (entry.value == null) {
          profile.remove(entry.key);
        } else {
          profile[entry.key] = entry.value;
        }
      }
      return {...profile};
    }
    expect(path, '$_records/id');
    expect(body.containsKey('kind'), isFalse);
    expect(body['expectedVersion'], latest!['version']);
    if (conflict) throw const ApiException(409, code: 'HEALTH_RECORD_CONFLICT');
    return latest = {
      ...latest!,
      ...body,
      'version': (latest!['version'] as int) + 1,
    };
  }

  @override
  Future<void> deleteNoContent(String path) async {
    expect(path, '$_records/id');
    await pendingDelete?.future;
    latest = null;
  }
}

void main() {
  Future<void> showPage(
    WidgetTester tester,
    _HealthApi api,
    Stream<WorkspaceEvent> events,
  ) async {
    final store = HealthStore(HealthClient(api), events);
    addTearDown(store.dispose);
    await tester.pumpWidget(
      MaterialApp(home: HealthPage(store: store, active: true)),
    );
    await tester.pumpAndSettle();
  }

  Future<void> tap(WidgetTester tester, String label) async {
    final text = find.text(label);
    await tester.tap(
      text.evaluate().isEmpty ? find.byTooltip(label) : text.last,
    );
    await tester.pumpAndSettle();
  }

  Future<void> save(WidgetTester tester) async {
    final button = find.widgetWithText(FilledButton, '保存');
    await tester.ensureVisible(button);
    await tester.tap(button);
    await tester.pumpAndSettle();
  }

  test('coalesces identical reads and invalidation in the same turn', () async {
    final api = _HealthApi();
    final events = StreamController<WorkspaceEvent>(sync: true);
    final store = HealthStore(HealthClient(api), events.stream);
    addTearDown(api.close);
    addTearDown(events.close);
    addTearDown(store.dispose);
    var notifications = 0;
    store.addListener(() => notifications++);
    await Future.wait([
      store.records(HealthKind.water),
      store.records(HealthKind.water),
    ]);
    expect(api.listReads, 1);
    store.invalidate();
    events.add((name: 'health_updated', data: {}));
    await Future<void>.delayed(Duration.zero);
    expect(notifications, 1);
  });

  testWidgets(
    'deletion invalidates the visible list after its detail is removed',
    (tester) async {
      final api = _HealthApi()
        ..latest = {
          'id': 'id',
          'version': 1,
          'kind': 'water',
          'title': '删除中的记录',
          'occurredAt': '2026-11-30T01:00:00Z',
          'details': {'volumeMl': 250},
        }
        ..pendingDelete = Completer<void>();
      addTearDown(api.close);
      await tester.binding.setSurfaceSize(const Size(1100, 800));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      await showPage(tester, api, const Stream.empty());
      await tap(tester, '删除中的记录');
      await tap(tester, '更多记录操作');
      await tap(tester, '删除记录');
      await tester.tap(find.text('确认删除'));
      await tester.pump();
      await tester.tap(find.text('全部记录'));
      await tester.pump(const Duration(milliseconds: 400));
      await tester.tap(find.text('饮水').last);
      await tester.pumpAndSettle();
      expect(find.text('选择一条健康记录查看详情'), findsOneWidget);
      expect(find.text('删除中的记录'), findsOneWidget);
      api.pendingDelete!.complete();
      await tester.pumpAndSettle();
      expect(find.text('删除中的记录'), findsNothing);
    },
  );

  testWidgets(
    'record conflict preserves unsaved input and keeps the editor open',
    (tester) async {
      final api = _HealthApi()
        ..latest = {
          'id': 'id',
          'version': 1,
          'kind': 'water',
          'title': '原记录',
          'occurredAt': '2026-11-30T01:00:00Z',
          'details': {'volumeMl': 250},
        }
        ..conflict = true;
      addTearDown(api.close);
      await showPage(tester, api, const Stream.empty());
      await tap(tester, '原记录');
      await tap(tester, '编辑记录');
      final title = find.widgetWithText(TextFormField, '标题（必填）');
      await tester.enterText(title, '未提交的标题');
      await save(tester);
      expect(find.text('编辑健康记录'), findsOneWidget);
      expect(tester.widget<TextFormField>(title).controller!.text, '未提交的标题');
      expect(find.textContaining('最新'), findsWidgets);
      expect(api.latest!['title'], '原记录');
    },
  );

  testWidgets(
    'profile clears a field and record create, filter, edit and confirm delete',
    (tester) async {
      final api = _HealthApi();
      addTearDown(api.close);
      await showPage(tester, api, const Stream.empty());
      await tap(tester, '健康档案');
      await tester.enterText(find.byKey(const ValueKey('heightCm')), '');
      await save(tester);
      expect(api.profilePatch, {'heightCm': null});

      await tap(tester, '全部记录');
      await tap(tester, '饮水');
      expect(api.filter, 'water');
      await tap(tester, '新增记录');
      await save(tester);
      expect(find.text('请输入标题'), findsOneWidget);
      await tester.enterText(
        find.widgetWithText(TextFormField, '标题（必填）'),
        '散步后喝水',
      );
      final volume = find.byKey(const ValueKey('volumeMl'));
      await tester.enterText(volume, '0');
      await save(tester);
      expect(api.creates, 0);
      expect(find.text('请输入大于 0 的数值'), findsOneWidget);
      await tester.enterText(volume, '250');
      await save(tester);
      expect(api.latest!['kind'], 'water');
      expect(api.latest!['occurredAt'], endsWith('Z'));
      expect(api.latest!['details'], {'volumeMl': 250});

      await tap(tester, '散步后喝水');
      expect(find.text('250'), findsOneWidget);
      await tap(tester, '编辑记录');
      await tester.enterText(volume, '300');
      await save(tester);
      expect(find.text('300'), findsOneWidget);
      await tap(tester, '更多记录操作');
      await tap(tester, '删除记录');
      await tap(tester, '取消');
      expect(api.latest, isNotNull);
      await tap(tester, '更多记录操作');
      await tap(tester, '删除记录');
      await tap(tester, '确认删除');
      expect(api.latest, isNull);
      expect(find.text('还没有这类健康记录'), findsOneWidget);
    },
  );

  testWidgets('wide health layout keeps the list beside the selected detail', (
    tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(1100, 800));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final api = _HealthApi();
    addTearDown(api.close);
    await showPage(tester, api, const Stream.empty());
    await tap(tester, '新增记录');
    await tester.enterText(
      find.widgetWithText(TextFormField, '标题（必填）'),
      '平板饮水',
    );
    await tester.tap(find.byType(DropdownButtonFormField<HealthKind>));
    await tester.pumpAndSettle();
    await tap(tester, '饮水');
    await tester.enterText(find.byKey(const ValueKey('volumeMl')), '250');
    await save(tester);
    expect(find.textContaining('250 mL'), findsOneWidget);
    await tap(tester, '平板饮水');
    expect(find.text('健康记录详情'), findsOneWidget);
    expect(find.text('平板饮水'), findsNWidgets(2));
    expect(find.text('250'), findsOneWidget);
  });

  testWidgets('new symptoms can link exercise and record resolution', (
    tester,
  ) async {
    final api = _HealthApi()
      ..related.add({
        'id': 'exercise-id',
        'kind': 'exercise',
        'version': 1,
        'title': '早间慢跑',
        'occurredAt': '2026-11-30T01:00:00Z',
        'details': {'durationMinutes': 25},
      });
    addTearDown(api.close);
    await showPage(tester, api, const Stream.empty());
    await tap(tester, '全部记录');
    await tap(tester, '症状');
    await tap(tester, '新增记录');
    await tester.enterText(
      find.widgetWithText(TextFormField, '标题（必填）'),
      '膝盖不适',
    );
    final picker = find.text('关联饮食或运动');
    await tester.ensureVisible(picker);
    await tap(tester, '关联饮食或运动');
    await tap(tester, '早间慢跑');
    final status = find.text('未设置');
    await tester.ensureVisible(status);
    await tap(tester, '未设置');
    await tap(tester, '已缓解');
    await tester.enterText(find.byKey(const ValueKey('severity')), '4');
    await save(tester);
    expect(api.latest!['details'], {
      'severity': 4,
      'resolved': true,
      'relatedRecordId': 'exercise-id',
    });
  });

  testWidgets(
    'uncertain writes are not retried; refresh failure keeps last record',
    (tester) async {
      final api = _HealthApi()..uncertain = true;
      addTearDown(api.close);
      final events = StreamController<WorkspaceEvent>.broadcast();
      addTearDown(events.close);
      await showPage(tester, api, events.stream);
      await tap(tester, '新增记录');
      await tester.enterText(
        find.widgetWithText(TextFormField, '标题（必填）'),
        '晨间测量',
      );
      await save(tester);
      expect(api.creates, 1);
      expect(find.text('晨间测量'), findsOneWidget);
      expect(find.textContaining('操作结果未确认'), findsOneWidget);

      api.readsFail = true;
      events.add((name: 'health_updated', data: {}));
      await tester.pumpAndSettle();
      expect(find.text('晨间测量'), findsOneWidget);
      expect(find.textContaining('记录读取失败'), findsOneWidget);
      api.readsFail = false;
      api.latest = null;
      events.add((name: 'ready', data: {}));
      await tester.pumpAndSettle();
      expect(find.text('晨间测量'), findsNothing);
      expect(find.text('还没有这类健康记录'), findsOneWidget);
    },
  );
}
