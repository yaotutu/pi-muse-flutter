import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:pi_muse_flutter/src/features/subagents/subagent_habits.dart';
import 'package:pi_muse_flutter/src/features/subagents/subagent_models.dart';
import 'package:pi_muse_flutter/src/network/api.dart';

class _Api extends MuseApi {
  _Api() : super(Uri.parse('https://muse.example'));

  @override
  Future<Json> delete(String path, [Json? body]) async {
    expect(path, '/api/habits/sms/hab_test');
    return {'deleted': true};
  }
}

void main() {
  testWidgets('deletion requires confirmation with the original text', (
    tester,
  ) async {
    final api = _Api();
    addTearDown(api.close);
    var reloads = 0;
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: SubagentHabits(
            api: api,
            subagentId: 'sms',
            habits: const [
              SubagentHabit(id: 'hab_test', text: '测试规则完整原文', source: 'manual'),
            ],
            reload: () async {
              reloads++;
              return true;
            },
          ),
        ),
      ),
    );
    await tester.tap(find.text('已归纳行为习惯（1）'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('测试规则完整原文'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('删除…'));
    await tester.pumpAndSettle();
    expect(find.widgetWithText(AlertDialog, '删除这条习惯？'), findsOneWidget);
    expect(find.widgetWithText(SelectableText, '测试规则完整原文'), findsOneWidget);
    expect(reloads, 0);
    await tester.tap(find.text('删除'));
    await tester.pumpAndSettle();
    expect(reloads, 1);
  });
}
