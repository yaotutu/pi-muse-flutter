import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';

import '../../network/api.dart';
import '../../shared/workspace_events.dart';
import 'browser_client.dart';

class BrowserControls extends StatefulWidget {
  const BrowserControls({
    super.key,
    required this.api,
    required this.events,
    required this.builder,
  });

  final MuseApi api;
  final Stream<WorkspaceEvent> events;
  final Widget Function(Widget? action, Widget? handoff) builder;

  @override
  State<BrowserControls> createState() => _BrowserControlsState();
}

class _BrowserControlsState extends State<BrowserControls> {
  static const _channel = MethodChannel('pi_muse/browser');
  late final _client = BrowserClient(widget.api);
  late final StreamSubscription<WorkspaceEvent> _events;
  late final AppLifecycleListener _lifecycle;
  bool _enabled = false;
  bool _opening = false;
  String? _reason;
  int _request = 0;

  @override
  void initState() {
    super.initState();
    _events = widget.events.listen((event) {
      if (event.name == 'ready' ||
          (event.name == 'browser_updated' &&
              const {'handoff', 'lifecycle'}.contains(event.data['scope']))) {
        unawaited(_refresh());
      }
    });
    _lifecycle = AppLifecycleListener(onResume: () => unawaited(_refresh()));
    unawaited(_refresh());
  }

  Future<void> _refresh() async {
    final request = ++_request;
    try {
      final status = await _client.status();
      if (!mounted || request != _request) return;
      setState(() {
        _enabled = status.enabled;
        _reason = status.enabled ? status.handoffReason : null;
      });
    } on ApiException catch (error) {
      if (!mounted || request != _request) return;
      if (const {401, 403, 404}.contains(error.status)) {
        setState(() {
          _enabled = false;
          _reason = null;
        });
      }
    }
  }

  Future<void> _open() async {
    if (_opening) return;
    setState(() => _opening = true);
    try {
      final uri = await _client.launchUri();
      if (!mounted) return;
      if (await _channel.invokeMethod<bool>('openViewer', uri.toString()) !=
          true) {
        throw const ApiException(0);
      }
    } catch (error) {
      if (!mounted) return;
      final message = error is ApiException && error.status == 503
          ? '服务端浏览器暂不可用，请启动后重试'
          : '无法打开浏览器操控页，请重试';
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text(message)));
    } finally {
      if (mounted) setState(() => _opening = false);
    }
  }

  @override
  void dispose() {
    _lifecycle.dispose();
    unawaited(_events.cancel());
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final reason = _reason;
    return widget.builder(
      _enabled
          ? IconButton(
              tooltip: '浏览器操控',
              onPressed: _opening ? null : _open,
              icon: const Icon(Icons.language),
            )
          : null,
      reason == null
          ? null
          : MaterialBanner(
              content: Semantics(
                liveRegion: true,
                child: Text(
                  '浏览器需要你接管\n$reason',
                  maxLines: 3,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
              actions: [
                TextButton(
                  onPressed: _opening ? null : _open,
                  child: const Text('打开操控页'),
                ),
              ],
            ),
    );
  }
}
