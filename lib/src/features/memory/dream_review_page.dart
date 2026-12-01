import 'package:material_ui/material_ui.dart';

import '../../network/api.dart';

const _dreamPath = '/api/dream';

class DreamSuggestion {
  DreamSuggestion(Json row)
    : id = row['id'] as String,
      text = row['text'] as String,
      target = row['suggestedTarget'] as String,
      change = row['memoryChange'] as Json?;

  final String id;
  final String text;
  final String target;
  final Json? change;

  String get heading => switch (change?['op']) {
    'edit' => '修改记忆',
    'delete' => '删除记忆',
    _ => switch (target) {
      'memory' => '新增记忆',
      'user' => '补充用户资料',
      'soul' => '补充助手人设',
      'instructions' => '补充助手指令',
      _ => '整理建议',
    },
  };

  String? get original =>
      (change?['expectedVersion'] as Json?)?['text'] as String?;
  bool get deletesMemory => change?['op'] == 'delete';
}

Future<List<DreamSuggestion>> readDreamSuggestions(MuseApi api) async {
  final result = await api.get(_dreamPath);
  return (result['pending'] as List)
      .cast<Json>()
      .map(DreamSuggestion.new)
      .toList();
}

class DreamReviewPage extends StatefulWidget {
  const DreamReviewPage({super.key, required this.api});

  final MuseApi api;

  @override
  State<DreamReviewPage> createState() => _DreamReviewPageState();
}

class _DreamReviewPageState extends State<DreamReviewPage> {
  late var _suggestions = readDreamSuggestions(widget.api);

  Future<void> _refresh() async {
    final next = readDreamSuggestions(widget.api);
    setState(() {
      _suggestions = next;
    });
    try {
      await next;
    } catch (_) {
      // FutureBuilder 展示读取失败状态。
    }
  }

  Future<void> _open(DreamSuggestion row) async {
    final review = _SuggestionPage(api: widget.api, suggestion: row);
    if (row.deletesMemory) {
      await showDialog<void>(
        context: context,
        barrierDismissible: false,
        builder: (_) => review,
      );
    } else {
      await Navigator.of(
        context,
      ).push<void>(MaterialPageRoute(builder: (_) => review));
    }
    if (mounted) await _refresh();
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('整理建议')),
    body: FutureBuilder(
      future: _suggestions,
      builder: (context, snapshot) {
        if (snapshot.connectionState != ConnectionState.done) {
          return const Center(child: CircularProgressIndicator());
        }
        if (snapshot.hasError) {
          return Center(
            child: TextButton(
              onPressed: _refresh,
              child: const Text('读取失败，重试'),
            ),
          );
        }
        final rows = snapshot.requireData;
        return RefreshIndicator(
          onRefresh: _refresh,
          child: ListView(
            physics: const AlwaysScrollableScrollPhysics(),
            children: [
              if (rows.isEmpty) const ListTile(title: Text('暂无待处理建议')),
              for (final row in rows)
                ListTile(
                  title: Text(row.heading),
                  subtitle: Text(
                    row.text,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                  ),
                  trailing: const Icon(Icons.chevron_right),
                  onTap: () => _open(row),
                ),
            ],
          ),
        );
      },
    ),
  );
}

class _SuggestionPage extends StatefulWidget {
  const _SuggestionPage({required this.api, required this.suggestion});

  final MuseApi api;
  final DreamSuggestion suggestion;

  @override
  State<_SuggestionPage> createState() => _SuggestionPageState();
}

class _SuggestionPageState extends State<_SuggestionPage> {
  bool _busy = false;
  bool _stale = false;
  bool _unconfirmed = false;
  String? _error;

  Future<void> _resolve(String action) async {
    if (_busy || _unconfirmed || (_stale && action == 'apply')) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    final id = widget.suggestion.id;
    try {
      await widget.api.post('$_dreamPath/pending/${Uri.encodeComponent(id)}', {
        'action': action,
      });
      if (mounted) Navigator.of(context).pop();
    } catch (error) {
      if (error is ApiException && error.code == 'stale_memory') {
        _stale = true;
        _error = '原记忆已被修改或删除，这条建议已失效。';
      } else if (isWriteOutcomeUnknown(error) ||
          (error is ApiException && error.status == 404)) {
        try {
          final pending = await readDreamSuggestions(widget.api);
          if (!pending.any((row) => row.id == id)) {
            if (mounted) Navigator.of(context).pop();
            return;
          }
          _error = '建议仍待处理，请重试。';
        } catch (_) {
          _unconfirmed = true;
          _error = '无法确认处理结果，请返回列表刷新。';
        }
      } else {
        _error = '无法处理这条建议，请稍后重试。';
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final row = widget.suggestion;
    if (row.deletesMemory) {
      final colors = Theme.of(context).colorScheme;
      return PopScope(
        canPop: !_busy,
        child: AlertDialog(
          scrollable: true,
          title: const Text('删除这条记忆？'),
          content: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              SelectableText(row.original!),
              if (_error case final message?) ...[
                const SizedBox(height: 12),
                Text(message, style: TextStyle(color: colors.error)),
              ],
            ],
          ),
          actions: [
            TextButton(
              onPressed: _busy ? null : () => Navigator.of(context).pop(),
              child: const Text('取消'),
            ),
            TextButton(
              onPressed: _busy || _unconfirmed
                  ? null
                  : () => _resolve('dismiss'),
              child: const Text('忽略建议'),
            ),
            FilledButton(
              style: FilledButton.styleFrom(
                backgroundColor: colors.error,
                foregroundColor: colors.onError,
              ),
              onPressed: _busy || _stale || _unconfirmed
                  ? null
                  : () => _resolve('apply'),
              child: Text(_busy ? '处理中…' : '删除'),
            ),
          ],
        ),
      );
    }
    return PopScope(
      canPop: !_busy,
      child: Scaffold(
        appBar: AppBar(title: Text(row.heading)),
        body: ListView(
          padding: const EdgeInsets.all(16),
          children: [
            if (row.original case final original?) ...[
              const Text('原记忆'),
              SelectableText(original),
              const SizedBox(height: 16),
            ],
            const Text('建议内容'),
            SelectableText(row.text),
            if (_error case final message?) ...[
              const SizedBox(height: 16),
              Text(message),
            ],
            const SizedBox(height: 24),
            OverflowBar(
              spacing: 8,
              overflowSpacing: 8,
              children: [
                TextButton(
                  onPressed: _busy || _unconfirmed
                      ? null
                      : () => _resolve('dismiss'),
                  child: const Text('忽略'),
                ),
                FilledButton(
                  onPressed: _busy || _stale || _unconfirmed
                      ? null
                      : () => _resolve('apply'),
                  child: Text(_busy ? '处理中…' : '采纳'),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
