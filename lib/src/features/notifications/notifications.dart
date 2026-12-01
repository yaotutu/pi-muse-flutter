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
        isLabelVisible: _inbox.hasUnread,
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
  bool markingAll = false;

  bool get hasUnread => _records.values.any((item) => item['readAt'] == null);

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

  Future<void> _writeRead(String id) async {
    final row = await api.post(
      '/api/notifications/${Uri.encodeComponent(id)}/read',
    );
    if (_disposed) return;
    _merge(row);
    notifyListeners();
  }

  Future<void> markRead(String id) async {
    try {
      await _writeRead(id);
    } catch (_) {
      await refresh();
    }
  }

  Future<bool> markAllRead() async {
    if (_disposed || markingAll || loading || failed) return false;
    // 只处理点击时已同步的未读，操作期间新通知继续保留未读。
    final ids = _records.values
        .where((item) => item['readAt'] == null)
        .map((item) => item['id'] as String)
        .toList();
    markingAll = true;
    notifyListeners();
    var succeeded = true;
    try {
      for (final id in ids) {
        if (_disposed) return false;
        try {
          if (_records[id]?['readAt'] == null) await _writeRead(id);
        } catch (_) {
          succeeded = false;
        }
      }
      if (!succeeded) await refresh();
      return succeeded;
    } finally {
      markingAll = false;
      if (!_disposed) notifyListeners();
    }
  }

  @override
  void dispose() {
    _disposed = true;
    unawaited(_events.cancel());
    super.dispose();
  }
}

class _InboxPage extends StatefulWidget {
  const _InboxPage({required this.inbox, required this.onOpenAgenda});

  final _Inbox inbox;
  final void Function(String id, Widget reminder) onOpenAgenda;

  @override
  State<_InboxPage> createState() => _InboxPageState();
}

class _InboxPageState extends State<_InboxPage> {
  final _expanded = <String>{};
  bool _unreadOnly = false;

  Future<void> _markAll() async {
    final success = await widget.inbox.markAllRead();
    if (!mounted || success) return;
    ScaffoldMessenger.of(
      context,
    ).showSnackBar(const SnackBar(content: Text('部分通知的已读状态未能确认，请刷新后重试')));
  }

  void _open(Json item) {
    if (item['readAt'] == null) {
      unawaited(widget.inbox.markRead(item['id'] as String));
    }
    final target = item['target'] as Json;
    if (target['kind'] == 'agenda_item') {
      widget.onOpenAgenda(target['itemId'] as String, _ReminderSnapshot(item));
    } else {
      Navigator.of(context).push<void>(
        MaterialPageRoute(
          builder: (_) => _RunResultPage(
            api: widget.inbox.api,
            target: target,
            notice: item,
          ),
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final inbox = widget.inbox;
    return ListenableBuilder(
      listenable: inbox,
      builder: (context, _) {
        final items = inbox.items
            .where((item) => !_unreadOnly || item['readAt'] == null)
            .toList();
        return Scaffold(
          appBar: AppBar(
            title: const Text('通知'),
            actions: [
              TextButton(
                onPressed:
                    inbox.hasUnread &&
                        !inbox.loading &&
                        !inbox.failed &&
                        !inbox.markingAll
                    ? _markAll
                    : null,
                child: Text(inbox.markingAll ? '正在标记…' : '全部标为已读'),
              ),
            ],
          ),
          body: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: 16,
                  vertical: 8,
                ),
                child: SegmentedButton<bool>(
                  segments: const [
                    ButtonSegment(value: false, label: Text('全部')),
                    ButtonSegment(value: true, label: Text('未读')),
                  ],
                  selected: {_unreadOnly},
                  onSelectionChanged: (selection) =>
                      setState(() => _unreadOnly = selection.single),
                ),
              ),
              if (inbox.loading || inbox.markingAll)
                const LinearProgressIndicator(),
              Expanded(
                child: RefreshIndicator(
                  onRefresh: inbox.refresh,
                  child: ListView(
                    physics: const AlwaysScrollableScrollPhysics(),
                    children: [
                      if (inbox.failed)
                        TextButton(
                          onPressed: inbox.refresh,
                          child: const Text('读取失败，点此重试'),
                        )
                      else if (!inbox.loading && items.isEmpty)
                        ListTile(title: Text(_unreadOnly ? '没有未读通知' : '暂无通知')),
                      for (final item in items) _row(context, item),
                    ],
                  ),
                ),
              ),
            ],
          ),
        );
      },
    );
  }

  Widget _row(BuildContext context, Json item) {
    final id = item['id'] as String;
    final body = item['body'] as String?;
    final expanded = _expanded.contains(id);
    return ListTile(
      key: ValueKey(id),
      leading: Badge(
        isLabelVisible: item['readAt'] == null,
        child: const Icon(Icons.notifications_outlined),
      ),
      title: Text(item['title'] as String),
      subtitle: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(_notificationTime(context, item)),
          if (body != null)
            Text(
              body,
              maxLines: expanded ? null : 2,
              overflow: expanded ? null : TextOverflow.ellipsis,
            ),
        ],
      ),
      trailing: body == null
          ? null
          : IconButton(
              tooltip: expanded ? '收起预览' : '展开预览',
              icon: Icon(expanded ? Icons.expand_less : Icons.expand_more),
              onPressed: () => setState(() {
                if (expanded) {
                  _expanded.remove(id);
                } else {
                  _expanded.add(id);
                }
              }),
            ),
      onTap: () => _open(item),
    );
  }
}

String _notificationTime(BuildContext context, Json item) {
  final time = DateTime.parse(item['occurredAt'] as String).toLocal();
  final labels = MaterialLocalizations.of(context);
  return '${labels.formatShortDate(time)} ${labels.formatTimeOfDay(TimeOfDay.fromDateTime(time))}';
}

class _ReminderSnapshot extends StatelessWidget {
  const _ReminderSnapshot(this.item);

  final Json item;

  @override
  Widget build(BuildContext context) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(
          item['title'] as String,
          style: Theme.of(context).textTheme.titleMedium,
        ),
        if (item['body'] case final String body)
          Text(body, textAlign: TextAlign.center),
        Text(_notificationTime(context, item)),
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
