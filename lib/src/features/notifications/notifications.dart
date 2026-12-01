import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../../network/api.dart';
import '../../shared/workspace_events.dart';

class NotificationsButton extends StatefulWidget {
  const NotificationsButton({
    super.key,
    required this.api,
    required this.events,
    required this.onOpenAgenda,
  });

  final MuseApi api;
  final Stream<WorkspaceEvent> events;
  final void Function(String id, Widget reminder) onOpenAgenda;

  @override
  State<NotificationsButton> createState() => _NotificationsButtonState();
}

class _NotificationsButtonState extends State<NotificationsButton> {
  late final _inbox = _Inbox(widget.api, widget.events);

  @override
  void dispose() {
    _inbox.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: _inbox,
    builder: (context, _) => IconButton(
      tooltip: '通知',
      icon: Badge(
        isLabelVisible: _inbox.items.any((item) => item['readAt'] == null),
        child: const Icon(Icons.notifications_outlined),
      ),
      onPressed: () {
        unawaited(_inbox.refresh());
        Navigator.of(context).push<void>(
          MaterialPageRoute(
            builder: (_) =>
                _InboxPage(inbox: _inbox, onOpenAgenda: widget.onOpenAgenda),
          ),
        );
      },
    ),
  );
}

/// 用服务端 revision 补读，所有入口共用工作区已有的事件流。
class _Inbox extends ChangeNotifier {
  _Inbox(this.api, Stream<WorkspaceEvent> events) {
    _events = events.listen((event) {
      if (event.name == 'ready' || event.name == 'notification_updated') {
        unawaited(refresh());
      }
    });
    unawaited(refresh());
  }

  final MuseApi api;
  final Map<String, Json> _records = {};
  late final StreamSubscription<WorkspaceEvent> _events;
  int _cursor = 0;
  bool _disposed = false;
  bool _queued = false;
  bool loading = false;
  bool failed = false;

  List<Json> get items => _records.values.toList()
    ..sort(
      (a, b) =>
          (b['occurredAt'] as String).compareTo(a['occurredAt'] as String),
    );

  void _merge(Json row) {
    final id = row['id'] as String;
    if ((row['revision'] as int) > (_records[id]?['revision'] as int? ?? 0)) {
      _records[id] = row;
    }
  }

  Future<void> refresh() async {
    if (_disposed) return;
    if (loading) {
      _queued = true;
      return;
    }
    loading = true;
    failed = false;
    notifyListeners();
    try {
      bool more;
      do {
        _queued = false;
        final page = await api.get(
          '/api/notifications',
          query: {'after': '$_cursor'},
        );
        if (_disposed) return;
        for (final row in (page['notifications'] as List).cast<Json>()) {
          _merge(row);
        }
        final next = page['cursor'] as int;
        more = (page['hasMore'] == true && next > _cursor) || _queued;
        _cursor = next;
      } while (more);
    } catch (_) {
      failed = true;
    } finally {
      loading = false;
      if (!_disposed) notifyListeners();
    }
  }

  Future<void> markRead(String id) async {
    try {
      final row = await api.post(
        '/api/notifications/${Uri.encodeComponent(id)}/read',
      );
      if (_disposed) return;
      _merge(row);
      notifyListeners();
    } catch (_) {
      await refresh();
    }
  }

  @override
  void dispose() {
    _disposed = true;
    unawaited(_events.cancel());
    super.dispose();
  }
}

class _InboxPage extends StatelessWidget {
  const _InboxPage({required this.inbox, required this.onOpenAgenda});

  final _Inbox inbox;
  final void Function(String id, Widget reminder) onOpenAgenda;

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('通知')),
    body: ListenableBuilder(
      listenable: inbox,
      builder: (context, _) => RefreshIndicator(
        onRefresh: inbox.refresh,
        child: ListView(
          physics: const AlwaysScrollableScrollPhysics(),
          children: [
            if (inbox.loading) const LinearProgressIndicator(),
            if (inbox.failed)
              TextButton(
                onPressed: inbox.refresh,
                child: const Text('读取失败，点此重试'),
              )
            else if (!inbox.loading && inbox.items.isEmpty)
              const ListTile(title: Text('暂无通知')),
            for (final item in inbox.items)
              ListTile(
                leading: Badge(
                  isLabelVisible: item['readAt'] == null,
                  child: const Icon(Icons.notifications_outlined),
                ),
                title: Text(item['title'] as String),
                subtitle: Text(
                  [
                    if (item['body'] case final String body) body,
                    MaterialLocalizations.of(context).formatShortDate(
                      DateTime.parse(item['occurredAt'] as String).toLocal(),
                    ),
                  ].join('\n'),
                ),
                onTap: () {
                  if (item['readAt'] == null) {
                    unawaited(inbox.markRead(item['id'] as String));
                  }
                  final target = item['target'] as Json;
                  if (target['kind'] == 'agenda_item') {
                    onOpenAgenda(
                      target['itemId'] as String,
                      _ReminderSnapshot(item),
                    );
                  } else {
                    Navigator.of(context).push<void>(
                      MaterialPageRoute(
                        builder: (_) => _RunResultPage(
                          api: inbox.api,
                          target: target,
                          notice: item,
                        ),
                      ),
                    );
                  }
                },
              ),
          ],
        ),
      ),
    ),
  );
}

class _ReminderSnapshot extends StatelessWidget {
  const _ReminderSnapshot(this.item);

  final Json item;

  @override
  Widget build(BuildContext context) {
    final time = DateTime.parse(item['occurredAt'] as String).toLocal();
    final labels = MaterialLocalizations.of(context);
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(
          item['title'] as String,
          style: Theme.of(context).textTheme.titleMedium,
        ),
        if (item['body'] case final String body)
          Text(body, textAlign: TextAlign.center),
        Text(
          '${labels.formatShortDate(time)} ${labels.formatTimeOfDay(TimeOfDay.fromDateTime(time))}',
        ),
      ],
    );
  }
}

class _RunResultPage extends StatefulWidget {
  const _RunResultPage({
    required this.api,
    required this.target,
    required this.notice,
  });

  final MuseApi api;
  final Json target;
  final Json notice;

  @override
  State<_RunResultPage> createState() => _RunResultPageState();
}

class _RunResultPageState extends State<_RunResultPage> {
  late Future<Json> _result = _load();

  Future<Json> _load() async {
    final sessionId = widget.target['sessionId'] as String;
    final query = {'sessionId': sessionId};
    Future<void> verifySession() async {
      final session = await widget.api.get('/api/conversation', query: query);
      if (session['piSessionId'] != widget.target['piSessionId']) {
        throw const ApiException(404);
      }
    }

    await verifySession();
    final result = await widget.api.get(
      '/api/runs/status',
      query: {...query, 'runId': widget.target['runId'] as String},
    );
    await verifySession();
    return result;
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('执行详情')),
    body: FutureBuilder(
      future: _result,
      builder: (context, snapshot) => ListView(
        padding: const EdgeInsets.all(16),
        children: [
          Text(
            widget.notice['title'] as String,
            style: Theme.of(context).textTheme.titleLarge,
          ),
          if (widget.notice['body'] case final String body) Text(body),
          if (snapshot.connectionState != ConnectionState.done)
            const LinearProgressIndicator()
          else if (snapshot.error case ApiException(status: 404))
            const Text('原执行记录已不可用')
          else if (snapshot.hasError)
            TextButton(
              onPressed: () => setState(() => _result = _load()),
              child: const Text('读取失败，点此重试'),
            )
          else if (snapshot.data case final data?) ...[
            if (data['status'] case {'label': final String label}) Text(label),
            if (data['result'] case final String result) SelectableText(result),
          ],
        ],
      ),
    ),
  );
}
