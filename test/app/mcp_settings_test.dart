import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:pi_muse_flutter/src/network/api.dart';
import 'package:pi_muse_flutter/src/features/mcp/mcp_page.dart';
import 'package:pi_muse_flutter/src/features/appearance/appearance.dart';
import 'package:pi_muse_flutter/src/features/chat/chat_controller.dart';
import 'package:pi_muse_flutter/src/app/workspace_page.dart';

class _FakeMcpApi extends MuseApi {
  _FakeMcpApi() : super(Uri.parse('http://127.0.0.1'));

  final calls = <(String, String, Json?)>[];
  final servers = <String, Json>{
    'docs': {
      'name': 'docs',
      'transport': 'http',
      'enabled': true,
      'description': 'Official docs server',
      'timeout': 60,
      'status': 'connected',
      'error': null,
      'connectedAt': '2026-11-27T12:00:00.000Z',
      'toolCount': 1,
      'tools': [
        {
          'name': 'search_docs',
          'exposedName': 'mcp__docs__search_docs',
          'description': 'Search documentation',
        },
      ],
      'command': null,
      'args': <String>[],
      'cwd': null,
      'envKeys': <String>[],
      'url': 'https://example.com/mcp',
      'headerNames': ['Authorization'],
    },
  };
  final overrides = <String, bool>{};
  Completer<void>? overrideWrite;
  bool failOverviewRead = false;
  bool loseOverrideReply = false;
  bool losePatchReply = false;

  @override
  Future<Json> get(String path, {Map<String, String>? query}) async {
    if (path == '/api/browser/status') return {'enabled': false};
    calls.add(('GET', path, null));
    if (path == '/api/mcp/servers') {
      if (failOverviewRead) throw const ApiException(503);
      final list = servers.values.toList()
        ..sort((a, b) => (a['name'] as String).compareTo(b['name'] as String));
      return {'servers': list, 'diagnostics': <Json>[]};
    }
    if (path.startsWith('/api/mcp/servers/')) {
      final server = servers[Uri.decodeComponent(path.split('/').last)];
      if (server == null) throw const ApiException(404);
      return {'server': server};
    }
    if (path == '/api/assistant/mcp') {
      final list = servers.values.toList()
        ..sort((a, b) => (a['name'] as String).compareTo(b['name'] as String));
      return {
        'servers': [
          for (final server in list)
            {
              'name': server['name'],
              'transport': server['transport'],
              'description': server['description'],
              'globalEnabled': server['enabled'],
              'status': server['status'],
              'toolCount': server['toolCount'],
              'defaultEnabled': true,
              'enabled': overrides[server['name']] ?? true,
              'effectiveEnabled':
                  (server['enabled'] as bool) &&
                  (overrides[server['name']] ?? true),
            },
        ],
        'overrides': Map<String, bool>.from(overrides),
      };
    }
    throw UnimplementedError('Unexpected GET $path');
  }

  @override
  Future<Json> put(String path, Json body) async {
    calls.add(('PUT', path, body));
    if (path.startsWith('/api/mcp/servers/')) {
      final name = Uri.decodeComponent(path.split('/').last);
      final isStdio = body.containsKey('command');
      final headers = (body['headers'] as Map<String, dynamic>? ?? const {});
      final env = (body['env'] as Map<String, dynamic>? ?? const {});
      final entry = <String, dynamic>{
        'name': name,
        'transport': isStdio ? 'stdio' : 'http',
        'enabled': body['enabled'] ?? true,
        'description': body['description'] ?? '',
        'timeout': body['timeout'] ?? 60,
        'status': (body['enabled'] ?? true) ? 'connected' : 'disabled',
        'error': null,
        'connectedAt': null,
        'toolCount': 0,
        'tools': <Json>[],
        'command': isStdio ? body['command'] : null,
        'args': isStdio ? (body['args'] ?? <String>[]) : <String>[],
        'cwd': isStdio ? body['cwd'] : null,
        'envKeys': env.keys.toList(),
        'url': isStdio ? null : body['url'],
        'headerNames': headers.keys.toList(),
      };
      servers[name] = entry;
      return {'server': entry};
    }
    throw UnimplementedError('Unexpected PUT $path');
  }

  @override
  Future<Json> patch(String path, Json body) async {
    calls.add(('PATCH', path, body));
    final name = Uri.decodeComponent(path.split('/').last);
    if (path.startsWith('/api/assistant/mcp/')) {
      await overrideWrite?.future;
      overrides[name] = body['enabled'] as bool;
      if (loseOverrideReply) throw const ApiException(408);
      return await get('/api/assistant/mcp');
    }
    final current = Map<String, dynamic>.from(servers[name]!);
    if (body.containsKey('enabled')) {
      final enabled = body['enabled'] as bool;
      current['enabled'] = enabled;
      current['status'] = enabled ? 'connected' : 'disabled';
    }
    if (body.containsKey('description')) {
      current['description'] = body['description'];
    }
    if (body.containsKey('timeout')) {
      current['timeout'] = body['timeout'];
    }
    servers[name] = current;
    if (losePatchReply) throw const ApiException(0);
    return {'server': current};
  }

  @override
  Future<Json> post(String path, [Json? body]) async {
    calls.add(('POST', path, body));
    final segments = path.split('/');
    final name = Uri.decodeComponent(segments[segments.length - 2]);
    return {'server': servers[name]};
  }

  @override
  Future<Json> delete(String path, [Json? body]) async {
    calls.add(('DELETE', path, body));
    final name = Uri.decodeComponent(path.split('/').last);
    servers.remove(name);
    overrides.remove(name);
    return {'ok': true, 'name': name};
  }
}

void main() {
  testWidgets(
    'MCP toggle preserves another client’s edit after the page loads',
    (tester) async {
      final api = _FakeMcpApi();
      api.servers['search'] = {...api.servers['docs']!, 'name': 'search'};
      final write = api.overrideWrite = Completer<void>();
      await tester.binding.setSurfaceSize(const Size(800, 1200));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      await tester.pumpWidget(MaterialApp(home: McpPage(api: api)));
      await tester.pumpAndSettle();

      final switches = find.byType(Switch);
      await tester.tap(switches.first);
      await tester.pump();
      expect(tester.widget<Switch>(switches.last).onChanged, isNull);
      await tester.tap(switches.last);
      expect(api.calls.where((call) => call.$1 == 'PATCH'), hasLength(1));

      // Simulate another client editing the untouched service after our read.
      api.overrides['search'] = false;
      write.complete();
      await tester.pumpAndSettle();
      expect(api.overrides, {'docs': false, 'search': false});
      expect(tester.widget<Switch>(switches.last).value, isFalse);
      final patch = api.calls.singleWhere((call) => call.$1 == 'PATCH');
      expect(patch.$2, '/api/assistant/mcp/docs');
      expect(patch.$3, {'enabled': false});
      expect(api.calls.where((call) => call.$1 == 'PUT'), isEmpty);
    },
  );

  testWidgets('MCP recovery failure blocks writes until refresh', (
    tester,
  ) async {
    final api = _FakeMcpApi()..loseOverrideReply = true;
    await tester.pumpWidget(MaterialApp(home: McpPage(api: api)));
    await tester.pumpAndSettle();

    api.failOverviewRead = true;
    final toggle = find.byType(Switch);
    await tester.tap(toggle);
    await tester.pumpAndSettle();
    expect(api.overrides['docs'], isFalse);
    expect(tester.widget<Switch>(toggle).onChanged, isNull);
    expect(find.text('操作结果未确认，暂时无法读取 MCP 服务。'), findsOneWidget);
    await tester.pump(const Duration(seconds: 5));
    await tester.pumpAndSettle();
    expect(find.byType(SnackBar), findsNothing);

    api.failOverviewRead = false;
    await tester.tap(find.byTooltip('刷新状态'));
    await tester.pumpAndSettle();
    expect(tester.widget<Switch>(toggle).onChanged, isNotNull);
    expect(tester.widget<Switch>(toggle).value, isFalse);
    expect(api.calls.where((call) => call.$1 == 'PATCH'), hasLength(1));
  });

  testWidgets(
    'settings opens MCP page, toggles switches, adds/edits/reconnects/deletes server',
    (tester) async {
      final api = _FakeMcpApi();
      final chat = ChatController(api, () => api);
      addTearDown(chat.dispose);
      final appearance = AppearanceSettings(
        readPalette: () async => null,
        writePalette: (_) async {},
      );
      addTearDown(appearance.dispose);

      await tester.pumpWidget(
        MaterialApp(
          theme: museTheme(MusePalette.indigo.colors(Brightness.light)),
          home: WorkspacePage(
            chat: chat,
            api: chat.api,
            events: chat.workspaceEvents,
            appearance: appearance,
            connectionBuilder: (_) => const SizedBox(),
          ),
        ),
      );

      await tester.tap(find.text('设置'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('MCP 服务'));
      await tester.pumpAndSettle();

      expect(find.text('docs'), findsOneWidget);
      expect(find.text('已连接'), findsOneWidget);
      expect(find.text('请求头键：Authorization'), findsOneWidget);

      // Expand tools
      await tester.tap(find.text('可用工具（1）'));
      await tester.pumpAndSettle();
      expect(find.text('search_docs'), findsOneWidget);

      // Only the single chat switch should appear on each card
      expect(find.text('聊天可用'), findsOneWidget);
      expect(find.text('全局启用'), findsNothing);
      expect(find.text('主聊天可用'), findsNothing);

      // 提交后断线，按权威状态更新开关且只发送一次写请求。
      api.loseOverrideReply = true;
      await tester.tap(find.text('聊天可用'));
      await tester.pumpAndSettle();
      expect(api.overrides['docs'], isFalse);
      expect(tester.widget<Switch>(find.byType(Switch)).value, isFalse);
      expect(api.calls.where((call) => call.$1 == 'PATCH'), hasLength(1));
      expect(find.textContaining('已重新读取 MCP 服务'), findsOneWidget);
      api.loseOverrideReply = false;
      await tester.tap(find.text('聊天可用'));
      await tester.pumpAndSettle();
      expect(api.overrides['docs'], isTrue);

      // Edit description via PATCH (keeping headers intact)
      await tester.tap(find.text('编辑'));
      await tester.pumpAndSettle();
      await tester.enterText(
        find.widgetWithText(TextFormField, 'Official docs server'),
        'Updated docs description',
      );
      api.losePatchReply = true;
      await tester.tap(find.text('保存配置'));
      await tester.pumpAndSettle();
      expect(find.text('Updated docs description'), findsOneWidget);
      expect(
        api.calls.where(
          (call) => call.$1 == 'PATCH' && call.$2 == '/api/mcp/servers/docs',
        ),
        hasLength(1),
      );
      expect(api.servers['docs']!['description'], 'Updated docs description');
      expect(api.servers['docs']!['headerNames'], ['Authorization']);

      // Reconnect test
      await tester.tap(find.text('重连'));
      await tester.pumpAndSettle();
      expect(
        api.calls.any(
          (call) => call.$1 == 'POST' && call.$2.endsWith('/reconnect'),
        ),
        isTrue,
      );

      // Add a new stdio MCP server
      await tester.tap(find.byTooltip('添加 MCP 服务'));
      await tester.pumpAndSettle();
      await tester.enterText(
        find.widgetWithText(TextFormField, '服务名称'),
        'local-fs',
      );
      await tester.tap(find.text('本地命令 (stdio)'));
      await tester.pumpAndSettle();
      await tester.enterText(
        find.widgetWithText(TextFormField, '可执行命令'),
        'node',
      );
      await tester.enterText(
        find.widgetWithText(TextFormField, '命令参数（可选，每行一个）'),
        'server.js',
      );
      await tester.scrollUntilVisible(
        find.text('保存配置'),
        200,
        scrollable: find
            .descendant(
              of: find.byType(Form),
              matching: find.byType(Scrollable),
            )
            .first,
      );
      await tester.ensureVisible(find.text('保存配置'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('保存配置'));
      await tester.pumpAndSettle();
      expect(api.servers.containsKey('local-fs'), isTrue);
      expect(api.servers['local-fs']!['transport'], 'stdio');

      // Delete the newly added server
      await tester.drag(find.byType(ListView).last, const Offset(0, -500));
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.text('删除').last);
      await tester.pumpAndSettle();
      await tester.tap(find.text('删除').last);
      await tester.pumpAndSettle();
      await tester.tap(find.widgetWithText(FilledButton, '删除'));
      await tester.pumpAndSettle();
      expect(api.servers.containsKey('local-fs'), isFalse);

      expect(tester.takeException(), isNull);
    },
  );
}
