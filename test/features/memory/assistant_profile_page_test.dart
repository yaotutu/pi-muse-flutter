import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:pi_muse_flutter/src/features/memory/assistant_profile_page.dart';
import 'package:pi_muse_flutter/src/network/api.dart';

class _Api extends MuseApi {
  _Api() : super(Uri.parse('https://muse.example'));
  final profile = <String, dynamic>{
    'soul': '助手原文',
    'user': '用户原文',
    'instructions': '共享原文',
  };
  final writes = <Json>[];

  @override
  Future<Json> get(String path, {Map<String, String>? query}) async {
    if (path == '/api/assistant/instructions') {
      return {'instructions': profile['instructions']};
    }
    expect(path, '/api/profile');
    return Map.of(profile);
  }

  @override
  Future<Json> patch(String path, Json body) async {
    if (path == '/api/assistant/instructions') {
      writes.add(body);
      if (body['expectedInstructions'] != profile['instructions']) {
        throw const ApiException(409, code: 'INSTRUCTIONS_VERSION_CONFLICT');
      }
      profile['instructions'] = body['instructions'];
      return {'instructions': profile['instructions']};
    }
    expect(path, '/api/profile');
    writes.add(body);
    final field = body['field'] as String;
    if (body['expectedText'] != profile[field]) {
      throw const ApiException(409, code: 'PROFILE_VERSION_CONFLICT');
    }
    profile[field] = body['text'];
    return Map.of(profile);
  }
}

void main() {
  testWidgets('assistant instructions use their own versioned endpoint', (
    tester,
  ) async {
    final api = _Api();
    addTearDown(api.close);
    await tester.pumpWidget(MaterialApp(home: AssistantPage(api: api)));
    await tester.tap(find.text('助手指令'));
    await tester.pumpAndSettle();
    expect(find.text('共享原文'), findsOneWidget);
    await tester.tap(find.text('编辑'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), '共享草稿');
    await tester.pumpAndSettle();
    api.profile['instructions'] = '服务端最新指令';
    await tester.tap(find.text('保存'));
    await tester.pumpAndSettle();
    expect(find.text('共享草稿'), findsOneWidget);
    expect(find.text('服务端最新指令'), findsOneWidget);
    await tester.tap(find.text('已核对，保留草稿'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('保存'));
    await tester.pumpAndSettle();
    expect(api.writes.last, {
      'instructions': '共享草稿',
      'expectedInstructions': '服务端最新指令',
    });
    expect(api.profile['user'], '用户原文');
  });

  testWidgets('profile cancel does not save and conflict preserves the draft', (
    tester,
  ) async {
    final api = _Api();
    addTearDown(api.close);
    await tester.pumpWidget(MaterialApp(home: AssistantPage(api: api)));
    await tester.tap(find.text('我的资料'));
    await tester.pumpAndSettle();
    expect(find.text('用户原文'), findsOneWidget);
    await tester.tap(find.text('编辑'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), '取消的草稿');
    await tester.tap(find.text('取消'));
    await tester.pumpAndSettle();
    expect(api.writes, isEmpty);
    expect(find.text('用户原文'), findsOneWidget);
    await tester.tap(find.text('编辑'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), '平板草稿');
    await tester.pumpAndSettle();
    api.profile['user'] = 'Web 最新资料';
    await tester.tap(find.text('保存'));
    await tester.pumpAndSettle();
    expect(find.text('平板草稿'), findsOneWidget);
    expect(find.text('Web 最新资料'), findsOneWidget);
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
    expect(api.writes.last, {
      'field': 'user',
      'text': '平板草稿',
      'expectedText': 'Web 最新资料',
    });
    expect(api.profile['soul'], '助手原文');
    expect(find.text('平板草稿'), findsOneWidget);
    expect(find.byType(TextField), findsNothing);
  });
}
