import 'package:flutter/rendering.dart' show RenderParagraph;
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart' as flutter;
import 'package:flutter_markdown_plus/flutter_markdown_plus.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:markdown/markdown.dart' as md;
import 'package:material_ui/material_ui.dart';
import 'package:pi_muse_flutter/src/features/appearance/appearance.dart';
import 'package:pi_muse_flutter/src/features/chat/chat_controller.dart';
import 'package:pi_muse_flutter/src/features/chat/chat_attachment.dart';
import 'package:pi_muse_flutter/src/features/chat/chat_message_view.dart';

void main() {
  testWidgets(
    'narrow chat keeps headings close to body type at large text size',
    (tester) async {
      tester.view.physicalSize = const Size(320, 640);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      const markdown =
          '## 雨天备选：如果天气一直不好，就把行程放在室内。\n\n'
          '这里是一段正常正文，包含 **重点** 和 `inline code`。\n\n'
          '- 先找附近的展馆\n- 预留喝杯咖啡的时间\n\n'
          '> 验收示例引用。\n\n---\n\n![示例图片](https://example.invalid/image.png)';
      await tester.pumpWidget(
        MaterialApp(
          theme: museTheme(MusePalette.indigo.colors(Brightness.light)),
          builder: (context, child) => MediaQuery(
            data: MediaQuery.of(
              context,
            ).copyWith(textScaler: TextScaler.linear(2)),
            child: child!,
          ),
          home: const Scaffold(
            body: SingleChildScrollView(
              padding: EdgeInsets.symmetric(horizontal: 20),
              child: ChatMessageView(
                message: ChatMessage('reply', 'assistant', markdown),
              ),
            ),
          ),
        ),
      );
      final reply = tester.widget<MarkdownBody>(find.byType(MarkdownBody));
      final style = reply.styleSheet!;
      for (final heading in [
        style.h1!,
        style.h2!,
        style.h3!,
        style.h4!,
        style.h5!,
        style.h6!,
      ]) {
        expect(heading.fontSize! - style.p!.fontSize!, lessThanOrEqualTo(2));
      }
      final colors = museTheme(
        MusePalette.indigo.colors(Brightness.light),
      ).colorScheme;
      expect(style.p!.height, 1.65);
      expect(style.blockSpacing, 12);
      expect(style.strong!.color, isNull);
      expect(style.strong!.fontWeight, FontWeight.w600);
      expect(style.a!.color, colors.onSurface);
      expect(style.a!.decoration, TextDecoration.none);
      expect(style.code!.backgroundColor, colors.surfaceContainerLow);
      expect(
        (style.blockquoteDecoration! as BoxDecoration).border,
        Border(left: BorderSide(width: 4, color: colors.tertiary)),
      );
      expect(reply.selectable, isFalse);
      expect(find.text('示例图片'), findsOneWidget);
      expect(find.byType(Image), findsNothing);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('only usable business references look and act like links', (
    tester,
  ) async {
    const source =
        '## 普通标题\n\n1. **粗体**、`行内代码`、[网页标签](https://example.com)、'
        '<https://example.org>、失效引用、缺少入口、有效锚点';
    BusinessRef reference(String label, String kind, {int shift = 0}) {
      final start = source.indexOf(label) + shift;
      return BusinessRef(
        kind: kind,
        id: label,
        text: label,
        start: start,
        end: start + label.length,
      );
    }

    final theme = museTheme(MusePalette.indigo.colors(Brightness.light));
    final opened = <String>[];
    await tester.pumpWidget(
      MaterialApp(
        theme: theme,
        home: Builder(
          builder: (context) => Scaffold(
            body: ChatMessageView(
              message: ChatMessage(
                'reply',
                'assistant',
                source,
                businessRefs: [
                  reference('失效引用', 'agenda', shift: 1),
                  reference('缺少入口', 'health'),
                  reference('有效锚点', 'agenda'),
                ],
              ),
              businessRefNavigator: BusinessRefNavigator({
                'agenda': (ref) {
                  opened.add(ref.id);
                  showDialog<void>(
                    context: context,
                    builder: (_) => const AlertDialog(title: Text('轻量预览')),
                  );
                },
              }),
            ),
          ),
        ),
      ),
    );
    final spans = <TextSpan>[];
    final paragraphs = tester.renderObjectList<RenderParagraph>(
      find.descendant(
        of: find.byType(MarkdownBody),
        matching: find.byType(flutter.RichText),
      ),
    );
    for (final paragraph in paragraphs) {
      paragraph.text.visitChildren((span) {
        if (span is TextSpan) spans.add(span);
        return true;
      });
    }
    for (final label in [
      '普通标题',
      '粗体',
      '行内代码',
      '网页标签',
      'https://example.org',
      '失效引用',
      '缺少入口',
    ]) {
      final matching = spans.where(
        (span) => span.text?.contains(label) ?? false,
      );
      expect(matching, isNotEmpty, reason: label);
      for (final span in matching) {
        expect(span.recognizer, isNull, reason: label);
        expect(
          span.style?.color,
          isNot(theme.colorScheme.primary),
          reason: label,
        );
        expect(
          span.style?.decoration,
          isNot(TextDecoration.underline),
          reason: label,
        );
      }
    }
    final anchor = spans.singleWhere((span) => span.text == '有效锚点');
    expect(anchor.style?.color, theme.colorScheme.primary);
    expect(anchor.style?.decoration, TextDecoration.underline);
    expect(
      tester.semantics
          .simulatedAccessibilityTraversal()
          .where((node) => node.getSemanticsData().flagsCollection.isLink)
          .map((node) => node.label),
      ['有效锚点'],
    );
    final paragraph = paragraphs.singleWhere(
      (paragraph) => paragraph.text.toPlainText().contains('有效锚点'),
    );
    final offset = paragraph.text.toPlainText().indexOf('有效锚点');
    final box = paragraph
        .getBoxesForSelection(
          TextSelection(baseOffset: offset, extentOffset: offset + 1),
        )
        .first;
    await tester.tapAt(paragraph.localToGlobal(box.toRect().center));
    await tester.pumpAndSettle();
    expect(opened, ['有效锚点']);
    expect(find.text('轻量预览'), findsOneWidget);
  });

  testWidgets('assistant line breaks survive rendering beside bold text', (
    tester,
  ) async {
    const title = '09:00–10:45 浙江省博物馆孤山馆区';
    const description = '主馆是「中国通史」。';
    const reply =
        '**$title**\n$description\n\n'
        '**11:45–13:00 午饭**\n楼外楼就在公园边。';
    await tester.pumpWidget(
      MaterialApp(
        theme: museTheme(MusePalette.indigo.colors(Brightness.light)),
        home: const Scaffold(
          body: ChatMessageView(
            message: ChatMessage('reply', 'assistant', reply),
          ),
        ),
      ),
    );
    final markdown = find.byType(MarkdownBody);
    final blocks = tester
        .widgetList<Text>(
          find.descendant(of: markdown, matching: find.byType(Text)),
        )
        .map((block) => block.data ?? block.textSpan?.toPlainText());
    expect(blocks, contains('$title\n$description'));
    expect(blocks, contains('11:45–13:00 午饭\n楼外楼就在公园边。'));
    expect(tester.widget<MarkdownBody>(markdown).data, reply);
  });

  testWidgets('partial copy is available only on the message selection page', (
    tester,
  ) async {
    const reply = 'Select **this** reply';
    final clipboard = <Object?>[];
    final messenger = tester.binding.defaultBinaryMessenger;
    messenger.setMockMethodCallHandler(SystemChannels.platform, (call) async {
      if (call.method == 'Clipboard.setData') clipboard.add(call.arguments);
      return null;
    });
    addTearDown(
      () => messenger.setMockMethodCallHandler(SystemChannels.platform, null),
    );
    await tester.pumpWidget(
      const MaterialApp(
        locale: Locale('zh'),
        supportedLocales: [Locale('zh')],
        localizationsDelegates: GlobalMaterialLocalizations.delegates,
        home: Scaffold(
          body: ChatMessageView(
            message: ChatMessage('reply', 'assistant', reply),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tester.longPress(find.text('Select this reply'));
    await tester.pumpAndSettle();
    expect(find.byType(AdaptiveTextSelectionToolbar), findsNothing);
    await tester.tap(find.byTooltip('选择文字'));
    await tester.pumpAndSettle();
    final source = find.text(reply);
    final painter = tester.renderObject<RenderParagraph>(
      find.descendant(of: source, matching: find.byType(flutter.RichText)),
    );
    final word = painter
        .getBoxesForSelection(
          const flutter.TextSelection(baseOffset: 0, extentOffset: 6),
        )
        .single;
    await tester.longPressAt(painter.localToGlobal(word.toRect().center));
    await tester.pumpAndSettle();
    expect(find.byType(AdaptiveTextSelectionToolbar), findsOneWidget);
    await tester.tap(find.text('复制'));
    await tester.pumpAndSettle();
    expect(clipboard, [
      {'text': 'Select'},
    ]);
    await tester.tap(find.byType(BackButton));
    await tester.pumpAndSettle();
    expect(find.text('Select this reply'), findsOneWidget);
    expect(tester.takeException(), isNull);
  }, variant: const TargetPlatformVariant({TargetPlatform.android}));

  testWidgets('ordered list numbers stay on one line at large text sizes', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(320, 640);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    const reply =
        '9. First\n10. Second\n\n'
        'A separate list.\n\n'
        '99. Third\n100. Fourth\n   - Nested bullet\n\n'
        'A list with a large starting number.\n\n'
        '999999999. Last';

    for (final scaler in [TextScaler.noScaling, TextScaler.linear(2)]) {
      await tester.pumpWidget(
        MaterialApp(
          theme: museTheme(MusePalette.indigo.colors(Brightness.light)),
          builder: (context, child) => MediaQuery(
            data: MediaQuery.of(context).copyWith(textScaler: scaler),
            child: child!,
          ),
          home: const Scaffold(
            body: SingleChildScrollView(
              padding: EdgeInsets.symmetric(horizontal: 16),
              child: ChatMessageView(
                message: ChatMessage('reply', 'assistant', reply),
              ),
            ),
          ),
        ),
      );

      for (final number in ['9.', '10.', '99.', '100.', '999999999.']) {
        final marker = find.text(number);
        expect(marker, findsOneWidget);
        final paragraph = tester.renderObject<RenderParagraph>(
          find.descendant(of: marker, matching: find.byType(flutter.RichText)),
        );
        final boxes = paragraph.getBoxesForSelection(
          flutter.TextSelection(baseOffset: 0, extentOffset: number.length),
        );
        expect(boxes, hasLength(1), reason: '$number wraps at $scaler');
        expect(boxes.single.right, lessThanOrEqualTo(paragraph.size.width));
      }
      expect(
        tester.getTopLeft(find.text('First')).dx,
        tester.getTopLeft(find.text('Fourth')).dx,
      );
      expect(find.text('•'), findsOneWidget);
      expect(tester.takeException(), isNull);
    }
  });

  testWidgets('paragraph-sized headings keep their inline meaning', (
    tester,
  ) async {
    const longLine =
        '下雨时就把路线上比较分散的景点换成同一片区的展馆，'
        '这样不用反复换车，也有时间坐下来歇一会儿。别忘了保留 **午饭时间**。';
    const text = '## 雨天路线\n\n## $longLine\n\n```text\n## $longLine\n```';
    await tester.pumpWidget(
      MaterialApp(
        theme: museTheme(MusePalette.indigo.colors(Brightness.light)),
        home: const Scaffold(
          body: SingleChildScrollView(
            child: ChatMessageView(
              message: ChatMessage('reply', 'assistant', text),
            ),
          ),
        ),
      ),
    );
    final reply = tester.widget<MarkdownBody>(find.byType(MarkdownBody));
    expect(reply.data, text);
    final rendered = md.Document(
      extensionSet: md.ExtensionSet.gitHubFlavored,
      blockSyntaxes: reply.blockSyntaxes,
    ).parseLines(text.split('\n')).cast<md.Element>();
    expect(rendered.map((node) => node.tag), ['h2', 'p', 'pre']);
    expect(rendered[1].children!.whereType<md.Element>().single.tag, 'strong');
    expect(rendered[2].textContent, contains('## $longLine'));
    expect(tester.takeException(), isNull);
  });

  testWidgets('user bubble aligns right and checks only confirmed sends', (
    tester,
  ) async {
    final message = ChatMessage(
      'user-1',
      'user',
      '你好',
      sentAt: DateTime(2026, 11, 23, 10, 15),
    );
    final theme = museTheme(MusePalette.indigo.colors(Brightness.light));
    await tester.pumpWidget(
      MaterialApp(
        theme: theme,
        home: Scaffold(
          body: Column(
            children: [
              ChatMessageView(message: message, confirmed: false),
              ChatMessageView(message: message),
            ],
          ),
        ),
      ),
    );

    final bubbles = find.byWidgetPredicate(
      (widget) =>
          widget is DecoratedBox &&
          widget.decoration is BoxDecoration &&
          (widget.decoration as BoxDecoration).color ==
              theme.colorScheme.primaryContainer,
    );
    expect(bubbles, findsNWidgets(2));
    final box = tester.getRect(find.byType(ChatMessageView).first);
    final bubble = tester.getRect(bubbles.first);
    expect(bubble.right, box.right);
    expect(bubble.width, lessThan(box.width));
    expect(find.text('10:15'), findsNWidgets(2));
    expect(find.byTooltip('已发送'), findsOneWidget);
    expect(find.byIcon(Icons.done_all), findsOneWidget);
    expect(
      find.descendant(
        of: find.byType(ChatMessageView).first,
        matching: find.byIcon(Icons.done_all),
      ),
      findsNothing,
    );
  });

  testWidgets('only assistant replies show a full row of actions', (
    tester,
  ) async {
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final time = DateTime(2026, 11, 23, 10, 15);
    var quotes = 0;
    for (final width in [360.0, 412.0]) {
      tester.view.physicalSize = Size(width, 640);
      await tester.pumpWidget(
        MaterialApp(
          theme: museTheme(MusePalette.indigo.colors(Brightness.light)),
          home: Scaffold(
            body: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16),
              child: Column(
                children: [
                  for (final role in ['user', 'assistant'])
                    ChatMessageView(
                      key: ValueKey(role),
                      message: ChatMessage(
                        role,
                        role,
                        '测试消息',
                        sentAt: time,
                        feedbackAvailable: true,
                      ),
                      onQuote: () => quotes++,
                      onReaction: (_) {},
                      onToggleSaved: (_) {},
                    ),
                ],
              ),
            ),
          ),
        ),
      );
      for (final role in ['user', 'assistant']) {
        final card = find.byKey(ValueKey(role));
        final buttons = find.descendant(
          of: card,
          matching: find.byType(IconButton),
        );
        final timestamp = find.descendant(
          of: card,
          matching: find.text('10:15'),
        );
        expect(timestamp, findsOneWidget);
        if (role == 'user') {
          expect(buttons, findsNothing);
          final sent = find.descendant(
            of: card,
            matching: find.byTooltip('已发送'),
          );
          expect(sent, findsOneWidget);
          expect(
            tester.getRect(card).bottom - tester.getRect(timestamp).top,
            lessThan(48),
          );
          continue;
        }
        expect(buttons, findsNWidgets(6));
        final rowY = tester.getCenter(buttons.first).dy;
        for (var i = 0; i < 6; i++) {
          final rect = tester.getRect(buttons.at(i));
          expect(rect.center.dy, rowY, reason: '$role at $width dp');
          expect(rect.width, greaterThanOrEqualTo(48));
          expect(rect.height, greaterThanOrEqualTo(48));
          expect(tester.getRect(card).contains(rect.center), isTrue);
        }
        if (width == 412) expect(tester.getCenter(timestamp).dy, rowY);
        final quote = find.descendant(
          of: card,
          matching: find.widgetWithIcon(
            IconButton,
            Icons.format_quote_outlined,
          ),
        );
        final edge = tester.getRect(quote).topLeft + const Offset(1, 1);
        await tester.tapAt(edge);
        await tester.pumpAndSettle();
      }
      expect(tester.takeException(), isNull);
    }
    expect(quotes, 2);
  }, variant: const TargetPlatformVariant({TargetPlatform.android}));

  testWidgets(
    'code panels use fence languages and preserve code on narrow screens',
    (tester) async {
      tester.view.physicalSize = const Size(320, 640);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      const code =
          'void main() {\n'
          '  final description = "A line long enough to scroll horizontally in the reply card.";\n'
          '\n'
          '}';
      const reply =
          '```dart\n$code\n```\n\n'
          '~~~json\n{"ok": true}\n~~~\n\n'
          '```\nplain code\n```';
      await tester.pumpWidget(
        MaterialApp(
          theme: museTheme(MusePalette.indigo.colors(Brightness.light)),
          home: const Scaffold(
            body: SingleChildScrollView(
              child: ChatMessageView(
                message: ChatMessage('reply', 'assistant', reply),
              ),
            ),
          ),
        ),
      );

      expect(find.text('dart'), findsOneWidget);
      expect(find.text('json'), findsOneWidget);
      expect(find.text('text'), findsNothing);
      expect(find.text(code), findsOneWidget);
      final scroll = tester.state<flutter.ScrollableState>(
        find.ancestor(
          of: find.text(code),
          matching: find.byWidgetPredicate(
            (widget) =>
                widget is flutter.Scrollable &&
                widget.axisDirection == AxisDirection.right,
          ),
        ),
      );
      expect(scroll.position.maxScrollExtent, greaterThan(0));
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('assistant footer copies the visible source once confirmed', (
    tester,
  ) async {
    const text = '**可见内容**\n下一行';
    const source = '<think>内部推理</think>\n\n$text';
    const streaming = ChatMessage('reply', 'assistant', source);
    final saved = ChatMessage(
      'reply',
      'assistant',
      source,
      sentAt: DateTime(2026, 11, 23, 10, 16),
    );
    final clipboardCalls = <MethodCall>[];
    final messenger =
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    messenger.setMockMethodCallHandler(SystemChannels.platform, (call) async {
      if (call.method == 'Clipboard.setData') clipboardCalls.add(call);
      return null;
    });
    addTearDown(
      () => messenger.setMockMethodCallHandler(SystemChannels.platform, null),
    );
    await tester.pumpWidget(
      MaterialApp(
        theme: museTheme(MusePalette.indigo.colors(Brightness.light)),
        home: Scaffold(
          body: Column(
            children: [
              const ChatMessageView(message: streaming, confirmed: false),
              ChatMessageView(message: saved),
            ],
          ),
        ),
      ),
    );

    expect(find.text('Pi Muse'), findsNothing);
    expect(find.text('10:16'), findsOneWidget);
    expect(find.byTooltip('复制'), findsOneWidget);
    expect(find.byTooltip('选择文字'), findsOneWidget);
    expect(
      find.descendant(
        of: find.byType(ChatMessageView).first,
        matching: find.byTooltip('复制'),
      ),
      findsNothing,
    );
    await tester.tap(find.byTooltip('复制'));
    await tester.pumpAndSettle();
    expect(clipboardCalls.single.arguments, {'text': text});
    expect(find.text('已复制'), findsOneWidget);
  });

  testWidgets('inline feedback verification fits a narrow message footer', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(320, 640);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    var checks = 0;
    await tester.pumpWidget(
      MaterialApp(
        theme: museTheme(MusePalette.indigo.colors(Brightness.light)),
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(
            context,
          ).copyWith(textScaler: TextScaler.linear(2)),
          child: child!,
        ),
        home: Scaffold(
          body: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: Column(
              children: [
                for (final role in ['user', 'assistant'])
                  ChatMessageView(
                    message: ChatMessage(
                      role,
                      role,
                      '测试消息',
                      sentAt: DateTime(2026, 11, 23, 10, 16),
                      feedbackAvailable: true,
                      reaction: MessageReaction.like,
                      saved: true,
                      attachments: role == 'user'
                          ? const [
                              ChatAttachment(
                                'memo',
                                'a-long-attachment-file-name-for-chat.txt',
                                'text/plain',
                                120,
                              ),
                            ]
                          : const [],
                    ),
                    onQuote: () {},
                    feedbackState: FeedbackRequestState.unconfirmed,
                    onReaction: (_) => fail('Unconfirmed feedback is locked'),
                    onToggleSaved: (_) =>
                        fail('Unconfirmed feedback is locked'),
                    onVerifyFeedback: () => checks++,
                  ),
              ],
            ),
          ),
        ),
      ),
    );

    expect(find.text('10:16').hitTestable(), findsNWidgets(2));
    expect(find.byTooltip('已发送'), findsOneWidget);
    expect(
      find.text('a-long-attachment-file-name-for-chat.txt'),
      findsOneWidget,
    );
    expect(
      find.descendant(
        of: find.byType(ChatMessageView).first,
        matching: find.byType(IconButton),
      ),
      findsNothing,
    );
    for (final icon in [Icons.thumb_up, Icons.bookmark]) {
      final buttons = find.widgetWithIcon(IconButton, icon);
      expect(buttons, findsOneWidget);
      final button = tester.widget<IconButton>(buttons);
      expect(button.isSelected, true);
      expect(button.onPressed, isNull);
    }
    final verify = find.byTooltip('核对反馈状态').hitTestable();
    expect(verify, findsOneWidget);
    await tester.tap(verify);
    expect(checks, 1);
    expect(tester.takeException(), isNull);
  });

  testWidgets('only confirmed eligible messages can be bookmarked', (
    tester,
  ) async {
    final changes = <bool>[];
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Column(
            children: [
              ChatMessageView(
                message: const ChatMessage(
                  'execution',
                  'assistant',
                  '<think>Hidden</think>',
                  feedbackAvailable: true,
                ),
                onToggleSaved: changes.add,
              ),
              ChatMessageView(
                message: const ChatMessage(
                  'notification',
                  'assistant',
                  'Notification',
                  source: 'notification',
                  feedbackAvailable: true,
                  saved: true,
                ),
                onToggleSaved: changes.add,
              ),
              ChatMessageView(
                message: const ChatMessage(
                  'pending',
                  'assistant',
                  'Generating',
                  feedbackAvailable: true,
                ),
                confirmed: false,
                onToggleSaved: changes.add,
              ),
            ],
          ),
        ),
      ),
    );

    expect(find.text('Hidden'), findsNothing);
    expect(find.text('无可显示的正文'), findsOneWidget);
    await tester.tap(find.byTooltip('收藏'));
    await tester.tap(find.byTooltip('取消收藏'));
    expect(changes, [true, false]);
  });

  test('chat text and action colors have readable contrast in both themes', () {
    double contrast(Color first, Color second) {
      final a = first.computeLuminance();
      final b = second.computeLuminance();
      return a > b ? (a + 0.05) / (b + 0.05) : (b + 0.05) / (a + 0.05);
    }

    for (final palette in MusePalette.values) {
      for (final brightness in Brightness.values) {
        final colors = palette.colors(brightness);
        final label = '${palette.id} ${brightness.name}';
        final pairs = [
          ('page', colors.onSurface, colors.surface),
          ('reply', colors.onSurface, colors.surfaceContainerLowest),
          ('bubble', colors.onPrimaryContainer, colors.primaryContainer),
          ('emphasis', colors.primary, colors.surfaceContainerLowest),
          ('inline code', colors.primary, colors.surfaceContainerLow),
          ('quote', colors.onSurfaceVariant, colors.surfaceContainerLow),
          ('tab label', colors.primary, colors.surface),
          (
            'tab indicator',
            colors.onSecondaryContainer,
            colors.secondaryContainer,
          ),
          ('send', colors.onTertiary, colors.tertiary),
        ];
        for (final (role, text, surface) in pairs) {
          expect(
            contrast(text, surface),
            greaterThanOrEqualTo(4.5),
            reason: '$label: $role',
          );
        }
      }
    }
  });
}
