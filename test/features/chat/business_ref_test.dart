import 'dart:async';

import 'package:flutter_markdown_plus/flutter_markdown_plus.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:pi_muse_flutter/src/features/chat/chat_controller.dart';
import 'package:pi_muse_flutter/src/features/chat/chat_message_view.dart';
import 'package:pi_muse_flutter/src/network/api.dart';

BusinessRef _ref({
  String kind = 'agenda_item',
  String id = 'item-1',
  String text = '买牛奶',
  int start = 0,
  int end = 3,
}) => BusinessRef.tryParse({
  'kind': kind,
  'id': id,
  'text': text,
  'start': start,
  'end': end,
})!;

const _reply = '今天的事项：买牛奶';

void main() {
  group('business reference', () {
    test('reads the reference of an assistant message', () {
      final refs = businessRefsFromMessage({
        'role': 'assistant',
        'references': [
          {
            'kind': 'agenda_item',
            'id': 'item-1',
            'text': '买牛奶',
            'start': 6,
            'end': 9,
          },
        ],
      });
      expect(refs.single.kind, 'agenda_item');
      expect(refs.single.id, 'item-1');
      expect(refs.single.text, '买牛奶');
      expect(refs.single.start, 6);
      expect(refs.single.end, 9);
    });

    test('ignores references outside assistant messages', () {
      final payload = {
        'references': [
          {'kind': 'agenda_item', 'id': 'item-1', 'text': '买牛奶'},
        ],
      };
      expect(businessRefsFromMessage({'role': 'user', ...payload}), isEmpty);
      expect(businessRefsFromMessage({'role': 'tool', ...payload}), isEmpty);
      expect(businessRefsFromMessage({'role': 'assistant'}), isEmpty);
    });

    test('drops a malformed reference without losing the message', () {
      final refs = businessRefsFromMessage({
        'role': 'assistant',
        'references': [
          {'id': 'item-1', 'text': '买牛奶', 'start': 0, 'end': 3},
          {'kind': 'agenda_item', 'text': '买牛奶', 'start': 0, 'end': 3},
          {'kind': 'agenda_item', 'id': 'item-1', 'start': 0, 'end': 3},
          {'kind': 'agenda_item', 'id': 'item-1', 'text': '买牛奶', 'start': 0},
          'not-a-reference',
          {
            'kind': 'agenda_item',
            'id': 'item-4',
            'text': '买牛奶',
            'start': -1,
            'end': 3,
          },
          {
            'kind': 'agenda_item',
            'id': 'item-5',
            'text': '买牛奶',
            'start': 3,
            'end': 3,
          },
        ],
      });
      expect(refs, isEmpty);
    });

    test('reads the references of a CUSTOM event', () {
      final references = businessRefsFromEvent({
        'type': 'CUSTOM',
        'name': 'business_references',
        'value': {
          'messageId': 'reply',
          'references': [
            {
              'kind': 'agenda_item',
              'id': 'item-1',
              'text': '买牛奶',
              'start': 0,
              'end': 3,
            },
          ],
        },
      });
      expect(references!.messageId, 'reply');
      expect(references.refs.single.id, 'item-1');
      expect(
        businessRefsFromEvent({'type': 'CUSTOM', 'name': 'agenda_receipt'}),
        isNull,
      );
      expect(businessRefsFromEvent({'type': 'TEXT_MESSAGE_CONTENT'}), isNull);
    });

    test('binds the reference to the exact span it points at', () {
      final binding = bindBusinessRefs(_reply, [_ref(start: 6, end: 9)]).single;
      expect(_reply.substring(binding.start, binding.end), '买牛奶');
    });

    test('does not bind a reference whose span disagrees with the text', () {
      // 区间指向别处时不绑定，也不按同样的文字重新查找。
      expect(bindBusinessRefs(_reply, [_ref(start: 0, end: 2)]), isEmpty);
      expect(bindBusinessRefs(_reply, [_ref(start: 100, end: 120)]), isEmpty);
      expect(
        bindBusinessRefs(_reply, [_ref(start: 6, end: 8, text: '买牛奶')]),
        isEmpty,
      );
    });

    test('keeps only one of two overlapping references', () {
      final bindings = bindBusinessRefs(_reply, [
        _ref(id: 'a', start: 6, end: 9),
        _ref(id: 'b', start: 7, end: 9),
      ]);
      expect(bindings.map((binding) => binding.ref.id), ['a']);
    });
  });

  group('business reference rendering', () {
    Future<void> pumpMessage(
      WidgetTester tester, {
      required List<BusinessRef> refs,
      required Map<String, BusinessRefOpener> openers,
      String text = '买牛奶',
    }) async {
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: ChatMessageView(
              message: ChatMessage(
                'reply',
                'assistant',
                text,
                businessRefs: refs,
              ),
              businessRefNavigator: BusinessRefNavigator(openers),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
    }

    testWidgets('the bound text opens the referenced record', (tester) async {
      final opened = <BusinessRef>[];
      await pumpMessage(
        tester,
        refs: [_ref(start: 0, end: 3)],
        openers: {'agenda_item': opened.add},
      );

      await tester.tap(find.text('买牛奶'));
      await tester.pumpAndSettle();

      expect(opened.single.id, 'item-1');
      expect(opened.single.kind, 'agenda_item');
    });

    testWidgets('the text stays plain without a view for the type', (
      tester,
    ) async {
      await pumpMessage(
        tester,
        refs: [_ref(start: 0, end: 3)],
        openers: const {},
      );

      final markdown = tester.widget<MarkdownBody>(find.byType(MarkdownBody));
      expect(markdown.data, '买牛奶');
      expect(find.text('买牛奶'), findsOneWidget);
    });

    testWidgets('the body keeps its text around the reference', (tester) async {
      await pumpMessage(
        tester,
        refs: [_ref(start: 6, end: 9)],
        openers: {'agenda_item': (_) {}},
        text: _reply,
      );

      final markdown = tester.widget<MarkdownBody>(find.byType(MarkdownBody));
      expect(
        markdown.data,
        matches(r'^今天的事项：\[买牛奶\]\(pi-muse-ref:[\da-f-]+\)$'),
      );
    });

    testWidgets('the body cannot forge a reference entry', (tester) async {
      final opened = <BusinessRef>[];
      await pumpMessage(
        tester,
        refs: const [],
        openers: {'agenda_item': opened.add},
        text: '[这里](pi-muse-ref:0)',
      );

      final markdown = tester.widget<MarkdownBody>(find.byType(MarkdownBody));
      // 没有引用时正文原样展示，正文里的链接不是本机的引用入口。
      expect(markdown.data, '[这里](pi-muse-ref:0)');
      await tester.tap(find.text('这里'));
      await tester.pumpAndSettle();
      expect(opened, isEmpty);
    });

    testWidgets('the body cannot forge the entry of a real reference', (
      tester,
    ) async {
      await pumpMessage(
        tester,
        refs: [_ref(start: 0, end: 3)],
        openers: {'agenda_item': (_) {}},
        text: '买牛奶 [这里](pi-muse-ref:0)',
      );

      final markdown = tester.widget<MarkdownBody>(find.byType(MarkdownBody));
      expect(
        markdown.data,
        matches(r'^\[买牛奶\]\(pi-muse-ref:[\da-f-]+\) \[这里\]\(pi-muse-ref:0\)$'),
      );
      final rendered = linkedAssistantText('买牛奶', [_ref()]);
      expect(businessRefLinkAt(rendered, '买牛奶', 'pi-muse-ref:0'), isNull);
    });

    test(
      'links remain aligned after a hidden block, and code remains literal',
      () {
        const source = '<think>买牛奶</think>\n\n`买牛奶`\n待办：买牛奶';
        final code = source.indexOf('买牛奶', source.indexOf('`'));
        final plain = source.lastIndexOf('买牛奶');
        final linked = linkedAssistantText(source, [
          _ref(start: 7, end: 10),
          _ref(start: code, end: code + 3),
          _ref(start: plain, end: plain + 3),
        ]);
        expect(linked.links, hasLength(1));
        expect(linked.source, startsWith('`买牛奶`\n待办：[买牛奶](pi-muse-ref:'));
      },
    );
  });

  test('the history read restores the references of a message', () async {
    final api = _HistoryApi();
    final chat = ChatController(api, () => api)..synchronized = true;
    addTearDown(chat.dispose);

    await chat.refresh(chat.active);

    final message = chat.active.history.single;
    expect(message.businessRefs.single.id, 'item-1');
    expect(message.businessRefs.single.kind, 'agenda_item');
  });

  test('the run stream records the references of the running reply', () async {
    final api = _RunApi();
    final chat = ChatController(api, () => api)..synchronized = true;
    addTearDown(chat.dispose);
    addTearDown(api.frames.close);
    await chat.refresh(chat.active);
    chat.setDraft('今天有什么日程');

    final sending = chat.send();
    api.frames.add(
      const SseFrame(
        data: {
          'type': 'TEXT_MESSAGE_CONTENT',
          'messageId': 'reply',
          'delta': _reply,
        },
      ),
    );
    await Future<void>.delayed(Duration.zero);
    api.frames.add(
      const SseFrame(
        data: {
          'type': 'CUSTOM',
          'name': 'business_references',
          'value': {
            'messageId': 'reply',
            'references': [
              {
                'kind': 'agenda_item',
                'id': 'item-1',
                'text': '买牛奶',
                'start': 6,
                'end': 9,
              },
            ],
          },
        },
      ),
    );
    await Future<void>.delayed(Duration.zero);

    expect(chat.active.submission!.businessRefs['reply']!.single.id, 'item-1');

    api.frames.add(const SseFrame(data: {'type': 'RUN_FINISHED'}));
    await api.frames.close();
    await sending;
  });

  test(
    'the run stream aligns the reply with the authoritative content',
    () async {
      final api = _RunApi();
      final chat = ChatController(api, () => api)..synchronized = true;
      addTearDown(chat.dispose);
      addTearDown(api.frames.close);
      await chat.refresh(chat.active);
      chat.setDraft('今天有什么日程');

      final sending = chat.send();
      // 流式文本按 SDK 的分块拼接，和历史里的段落分隔不一致。
      api.frames.add(
        const SseFrame(
          data: {
            'type': 'TEXT_MESSAGE_CONTENT',
            'messageId': 'reply',
            'delta': '好的，今天的事项：买牛奶',
          },
        ),
      );
      await Future<void>.delayed(Duration.zero);
      api.frames.add(
        const SseFrame(
          data: {
            'type': 'CUSTOM',
            'name': 'business_references',
            'value': {
              'messageId': 'reply',
              'content': _reply,
              'references': [
                {
                  'kind': 'agenda_item',
                  'id': 'item-1',
                  'text': '买牛奶',
                  'start': 6,
                  'end': 9,
                },
              ],
            },
          },
        ),
      );
      await Future<void>.delayed(Duration.zero);

      final reply = chat.active.messages
          .where((message) => message.role == 'assistant')
          .single;
      expect(reply.text, _reply);
      expect(
        bindBusinessRefs(reply.visibleText, reply.businessRefs),
        hasLength(1),
      );

      api.frames.add(const SseFrame(data: {'type': 'RUN_FINISHED'}));
      await api.frames.close();
      await sending;
    },
  );
}

/// 只提供会话历史的替身。
class _HistoryApi extends MuseApi {
  _HistoryApi() : super(Uri.parse('http://localhost'));

  @override
  Future<Json> get(String path, {Map<String, String>? query}) async {
    if (path == '/api/conversation') {
      return {
        'sessionId': query?['sessionId'],
        'piSessionId': 'binding',
        'revision': 'revision',
        'messages': [
          {
            'id': 'reply',
            'role': 'assistant',
            'content': _reply,
            'references': [
              {
                'kind': 'agenda_item',
                'id': 'item-1',
                'text': '买牛奶',
                'start': 6,
                'end': 9,
              },
            ],
          },
        ],
      };
    }
    return {};
  }
}

/// 只提供运行流的替身。
class _RunApi extends MuseApi {
  _RunApi() : super(Uri.parse('http://localhost'));

  final frames = StreamController<SseFrame>();

  @override
  Future<Json> get(String path, {Map<String, String>? query}) async {
    if (path == '/api/conversation') {
      return {
        'sessionId': query?['sessionId'],
        'piSessionId': 'binding',
        'revision': 'revision',
        'messages': const <Json>[],
      };
    }
    return {};
  }

  @override
  Stream<SseFrame> run(Json body) => frames.stream;
}
