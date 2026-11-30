import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../../network/api.dart';
import '../../shared/workspace_events.dart';
import 'health_client.dart';

/// 一个连接内合并相同的在途读取，并统一分发写入和服务端变更。
class HealthStore extends ChangeNotifier {
  HealthStore(this.client, Stream<WorkspaceEvent> events) {
    _events = events.where(isHealthRefreshEvent).listen((_) => invalidate());
  }

  final HealthClient client;
  late final StreamSubscription<WorkspaceEvent> _events;
  final _pending = <Object, Future<Object>>{};
  bool _disposed = false;
  bool _scheduled = false;

  Future<Json> profile() => _read('profile', client.profile);
  Future<HealthRecord> record(String id) =>
      _read(('record', id), () => client.record(id));
  Future<List<HealthRecord>> records(
    HealthKind? kind, {
    String? from,
    String? to,
  }) => _read((
    'records',
    kind,
    from,
    to,
  ), () => client.records(kind, from: from, to: to));

  Future<T> _read<T extends Object>(Object key, Future<T> Function() fetch) {
    if (_pending[key] case final Future<T> pending) return pending;
    final request = Future<T>.sync(fetch);
    _pending[key] = request;
    void done() {
      if (identical(_pending[key], request)) _pending.remove(key);
    }

    unawaited(
      request.then<void>(
        (_) => done(),
        onError: (Object _, StackTrace _) => done(),
      ),
    );
    return request;
  }

  Future<void> deleteRecord(String id) async {
    try {
      await client.deleteRecord(id);
    } catch (error) {
      if (isWriteOutcomeUnknown(error)) invalidate();
      rethrow;
    }
    invalidate();
  }

  void invalidate() {
    if (_disposed || _scheduled) return;
    _scheduled = true;
    scheduleMicrotask(() {
      _scheduled = false;
      if (_disposed) return;
      _pending.clear();
      notifyListeners();
    });
  }

  @override
  void dispose() {
    _disposed = true;
    _pending.clear();
    unawaited(_events.cancel());
    super.dispose();
  }
}
