import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:pi_muse_flutter/src/features/subagents/habit_progress.dart';
import 'package:pi_muse_flutter/src/network/api.dart';

class _Api extends MuseApi {
  _Api() : super(Uri.parse('https://muse.example'));

  final completion = Completer<void>();
  String? status;
  int count = 1;

  @override
  Future<Json> get(String path, {Map<String, String>? query}) async {
    expect(path, '/api/habits/sms');
    return {
      'unconsolidatedCount': count,
      'running': false,
      'lastRunStatus': status,
      'pendingSignals': [
        if (count > 0)
          {
            'summary': '测试通知摘要',
            'reaction': 'dislike',
            'saved': true,
            'comments': ['测试纠偏评论'],
            'commentsTruncated': true,
          },
      ],
    };
  }

  @override
  Future<Json> post(String path, [Json? body]) async {
    expect(path, '/api/habits/sms/consolidate');
    expect(body, isEmpty);
    await completion.future;
    return {'running': true};
  }
}

void main() {
  for (final succeeds in [true, false]) {
    testWidgets(
      'consolidation refreshes authoritative state (success=$succeeds)',
      (tester) async {
        final api = _Api();
        addTearDown(api.close);
        var reloads = 0;
        await tester.pumpWidget(
          MaterialApp(
            home: Scaffold(
              body: HabitProgress(
                api: api,
                path: '/api/habits/sms',
                reload: () async {
                  reloads++;
                  return true;
                },
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();
        expect(find.text('待归纳反馈 1 条'), findsOneWidget);
        await tester.tap(find.text('立即归纳'));
        await tester.pump();
        expect(
          tester.widget<FilledButton>(find.byType(FilledButton)).onPressed,
          isNull,
        );
        await tester.tap(find.text('待归纳反馈 1 条'));
        await tester.pumpAndSettle();
        expect(find.text('已展示 1 条，共 1 条'), findsOneWidget);
        expect(find.widgetWithText(SelectableText, '测试通知摘要'), findsOneWidget);
        expect(find.text('已点踩'), findsOneWidget);
        expect(find.text('已收藏'), findsOneWidget);
        expect(find.widgetWithText(SelectableText, '测试纠偏评论'), findsOneWidget);
        expect(find.text('部分评论内容已省略'), findsOneWidget);
        api.status = succeeds ? 'succeeded' : 'failed';
        api.count = succeeds ? 0 : 1;
        api.completion.complete();
        await tester.pumpAndSettle();
        expect(
          find.text(succeeds ? '暂无待归纳反馈' : '已展示 1 条，共 1 条'),
          findsOneWidget,
        );
        await tester.tap(find.text('关闭'));
        await tester.pumpAndSettle();
        expect(find.text(succeeds ? '最近归纳：成功' : '最近归纳：失败'), findsOneWidget);
        expect(find.text('待归纳反馈 ${api.count} 条'), findsOneWidget);
        expect(reloads, 1);
        expect(
          tester.widget<FilledButton>(find.byType(FilledButton)).onPressed,
          succeeds ? isNull : isNotNull,
        );
      },
    );
  }
}
