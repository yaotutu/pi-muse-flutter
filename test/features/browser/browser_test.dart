import 'dart:async';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:pi_muse_flutter/src/features/browser/browser_client.dart';
import 'package:pi_muse_flutter/src/features/browser/browser_controls.dart';
import 'package:pi_muse_flutter/src/network/api.dart';
import 'package:pi_muse_flutter/src/shared/workspace_events.dart';

class _Api extends MuseApi {
  _Api() : super(Uri.parse('https://muse.example:8443'));

  Json? handoff;
  bool enabled = true;
  String path = '/browser/launch?ticket=abc-123';
  int tickets = 0;
  Completer<Json>? issued;

  @override
  Future<Json> get(String path, {Map<String, String>? query}) async {
    expect(path, '/api/browser/status');
    return {'enabled': enabled, 'viewerPath': '/browser', 'handoff': handoff};
  }

  @override
  Future<Json> post(String path, [Json? body]) async {
    expect(path, '/api/browser/viewer-ticket');
    tickets++;
    return issued == null ? {'launchPath': this.path} : await issued!.future;
  }
}

void main() {
  test(
    'viewer launch is restricted to the current server and ticket route',
    () async {
      final api = _Api();
      addTearDown(api.close);
      final client = BrowserClient(api);
      expect(
        await client.launchUri(),
        Uri.parse('https://muse.example:8443/browser/launch?ticket=abc-123'),
      );
      for (final path in [
        '//other.example/browser/launch?ticket=abc',
        'https://muse.example:8443/browser/launch?ticket=abc',
        '/browser/launch?ticket=abc&token=secret',
        '/browser/launch?ticket=abc#other',
      ]) {
        api.path = path;
        await expectLater(client.launchUri(), throwsA(isA<ApiException>()));
      }
    },
  );

  testWidgets('handoff refreshes, opens once, and clears on return', (
    tester,
  ) async {
    final api = _Api();
    final events = StreamController<WorkspaceEvent>();
    addTearDown(api.close);
    addTearDown(events.close);
    const channel = MethodChannel('pi_muse/browser');
    final messenger = tester.binding.defaultBinaryMessenger;
    final calls = <MethodCall>[];
    messenger.setMockMethodCallHandler(channel, (call) async {
      calls.add(call);
      return true;
    });
    addTearDown(() => messenger.setMockMethodCallHandler(channel, null));
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: BrowserControls(
            api: api,
            events: events.stream,
            builder: (action, notice) => Column(
              children: [
                if (action != null)
                  IconButton(
                    tooltip: '浏览器操控',
                    onPressed: action,
                    icon: const Icon(Icons.language),
                  ),
                ?notice,
              ],
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.byTooltip('浏览器操控'), findsOneWidget);
    expect(find.text('打开操控页'), findsNothing);
    api.handoff = {'reason': '请完成登录'};
    events.add((name: 'browser_updated', data: {'scope': 'handoff'}));
    await tester.pumpAndSettle();
    expect(find.textContaining('请完成登录'), findsOneWidget);
    api.issued = Completer<Json>();
    await tester.tap(find.text('打开操控页'));
    await tester.pump();
    await tester.tap(find.byTooltip('浏览器操控'));
    expect(api.tickets, 1);
    api.issued!.complete({'launchPath': api.path});
    await tester.pumpAndSettle();
    expect(
      calls.single.arguments,
      'https://muse.example:8443/browser/launch?ticket=abc-123',
    );
    expect(calls.single.method, 'openViewer');
    api.handoff = null;
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await tester.pumpAndSettle();
    expect(find.text('打开操控页'), findsNothing);
    api.enabled = false;
    events.add((name: 'ready', data: {}));
    await tester.pumpAndSettle();
    expect(find.byTooltip('浏览器操控'), findsNothing);
  });
}
