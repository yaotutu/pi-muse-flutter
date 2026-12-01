import 'package:material_ui/material_ui.dart';

import '../../network/api.dart';
import 'dream_review_page.dart';

const _memoryPath = '/api/memories';
const _textLimit = 2000;

class AssistantPage extends StatelessWidget {
  const AssistantPage({super.key, required this.api});

  final MuseApi api;

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('助手')),
    body: ListView(
      children: [
        ListTile(
          leading: const Icon(Icons.memory_outlined),
          title: const Text('记忆'),
          trailing: const Icon(Icons.chevron_right),
          onTap: () => Navigator.of(
            context,
          ).push<void>(MaterialPageRoute(builder: (_) => MemoryPage(api: api))),
        ),
      ],
    ),
  );
}

class _Memory {
  _Memory(Json row)
    : id = row['id'] as String,
      text = row['text'] as String,
      updatedAt = row['updatedAt'] as String;

  final String id;
  final String text;
  final String updatedAt;

  String get path => '$_memoryPath/${Uri.encodeComponent(id)}';
  Json get version => {'updatedAt': updatedAt, 'text': text};
}

Future<List<_Memory>> _readMemories(MuseApi api) async {
  final data = await api.get(_memoryPath);
  return (data['memories'] as List).cast<Json>().map(_Memory.new).toList();
}

class MemoryPage extends StatefulWidget {
  const MemoryPage({super.key, required this.api});

  final MuseApi api;

  @override
  State<MemoryPage> createState() => _MemoryPageState();
}

class _MemoryPageState extends State<MemoryPage> {
  late Future<List<_Memory>> _rows = _readMemories(widget.api);
  late var _suggestionCount = _readSuggestionCount();
  String _query = '';

  Future<int?> _readSuggestionCount() async {
    try {
      return (await readDreamSuggestions(widget.api)).length;
    } catch (_) {
      // 数量暂不可用时仍可打开列表重试。
      return null;
    }
  }

  Future<void> _openSuggestions() async {
    await Navigator.of(context).push<void>(
      MaterialPageRoute(builder: (_) => DreamReviewPage(api: widget.api)),
    );
    if (mounted) await _refresh();
  }

  Future<void> _refresh() async {
    final next = _readMemories(widget.api);
    setState(() {
      _rows = next;
      _suggestionCount = _readSuggestionCount();
    });
    try {
      await next;
    } catch (_) {
      // FutureBuilder 展示读取状态，失败不能当作空记忆库。
    }
  }

  Future<void> _open(_Memory? item) async {
    await Navigator.of(context).push<void>(
      MaterialPageRoute(
        builder: (_) => _MemoryEditor(api: widget.api, item: item),
      ),
    );
    if (mounted) await _refresh();
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(
      title: const Text('记忆'),
      actions: [
        IconButton(
          tooltip: '新增记忆',
          icon: const Icon(Icons.add),
          onPressed: () => _open(null),
        ),
      ],
    ),
    body: Column(
      children: [
        FutureBuilder(
          future: _suggestionCount,
          builder: (context, snapshot) {
            final count = snapshot.data ?? 0;
            return ListTile(
              leading: const Icon(Icons.fact_check_outlined),
              title: const Text('整理建议'),
              trailing: count > 0
                  ? Badge(label: Text('$count'))
                  : const Icon(Icons.chevron_right),
              onTap: _openSuggestions,
            );
          },
        ),
        Padding(
          padding: const EdgeInsets.all(16),
          child: TextField(
            decoration: const InputDecoration(
              labelText: '搜索记忆',
              prefixIcon: Icon(Icons.search),
            ),
            onChanged: (value) =>
                setState(() => _query = value.trim().toLowerCase()),
          ),
        ),
        Expanded(
          child: FutureBuilder(
            future: _rows,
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
              final rows = snapshot.requireData
                  .where((row) => row.text.toLowerCase().contains(_query))
                  .toList();
              return RefreshIndicator(
                onRefresh: _refresh,
                child: ListView.builder(
                  physics: const AlwaysScrollableScrollPhysics(),
                  itemCount: rows.isEmpty ? 1 : rows.length,
                  itemBuilder: (context, index) {
                    if (rows.isEmpty) {
                      return ListTile(
                        title: Text(_query.isEmpty ? '暂无记忆' : '没有匹配的记忆'),
                      );
                    }
                    final row = rows[index];
                    final date = DateTime.tryParse(row.updatedAt)?.toLocal();
                    return ListTile(
                      title: Text(
                        row.text,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                      ),
                      subtitle: date == null
                          ? null
                          : Text(
                              MaterialLocalizations.of(
                                context,
                              ).formatShortDate(date),
                            ),
                      trailing: const Icon(Icons.chevron_right),
                      onTap: () => _open(row),
                    );
                  },
                ),
              );
            },
          ),
        ),
      ],
    ),
  );
}

class _MemoryEditor extends StatefulWidget {
  const _MemoryEditor({required this.api, required this.item});

  final MuseApi api;
  final _Memory? item;

  @override
  State<_MemoryEditor> createState() => _MemoryEditorState();
}

class _MemoryEditorState extends State<_MemoryEditor> {
  late final _text = TextEditingController(text: widget.item?.text);
  late _Memory? _base = widget.item;
  String? _error;
  bool _busy = false;
  bool _missing = false;
  bool _createUnconfirmed = false;
  _Memory? _latest;

  @override
  void dispose() {
    _text.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    final text = _text.text.trim();
    final base = _base;
    if (_busy ||
        _latest != null ||
        _missing ||
        _createUnconfirmed ||
        text.isEmpty ||
        text.length > _textLimit) {
      return;
    }
    await _write(() async {
      if (base == null) {
        final before = (await _readMemories(
          widget.api,
        )).map((row) => row.id).toSet();
        try {
          await widget.api.post(_memoryPath, {
            'text': text,
            'source': 'Android UI',
          });
        } catch (error) {
          if (!isWriteOutcomeUnknown(error)) rethrow;
          _createUnconfirmed = true;
          final after = await _readMemories(widget.api);
          if (after.any(
            (row) => !before.contains(row.id) && row.text == text,
          )) {
            return;
          }
          throw const ApiException(0);
        }
      } else {
        try {
          await widget.api.patch(base.path, {
            'text': text,
            'expectedVersion': base.version,
          });
        } catch (error) {
          if (!isWriteOutcomeUnknown(error)) rethrow;
          final current = await _readCurrent(base);
          if (current?.text == text) return;
          _setLatest(base, current);
          rethrow;
        }
      }
    });
  }

  Future<_Memory?> _readCurrent(_Memory base) async {
    try {
      return _Memory(await widget.api.get(base.path));
    } on ApiException catch (error) {
      if (error.status == 404) return null;
      rethrow;
    }
  }

  void _setLatest(_Memory base, _Memory? current) {
    _missing = current == null;
    if (current != null &&
        (current.text != base.text || current.updatedAt != base.updatedAt)) {
      _latest = current;
    }
  }

  Future<void> _delete() async {
    final base = _base;
    if (_busy || base == null || _latest != null || _missing) return;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('删除这条记忆？'),
        content: Text(base.text),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('取消'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('删除'),
          ),
        ],
      ),
    );
    if (!mounted || _busy || confirmed != true) return;
    await _write(() async {
      try {
        await widget.api.delete(base.path, {'expectedVersion': base.version});
      } catch (error) {
        if (!isWriteOutcomeUnknown(error)) rethrow;
        final current = await _readCurrent(base);
        if (current == null) return;
        _setLatest(base, current);
        rethrow;
      }
    });
  }

  Future<void> _write(Future<void> Function() operation) async {
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await operation();
      if (mounted) Navigator.of(context).pop();
    } catch (error) {
      final base = _base;
      var message = '操作失败，草稿已保留。';
      if (error is ApiException && error.code == 'MEMORY_CAPACITY_REACHED') {
        message = '记忆已满，请先删除不再需要的记忆。';
      } else if (base != null &&
          error is ApiException &&
          (error.status == 404 || error.status == 409)) {
        try {
          _setLatest(base, await _readCurrent(base));
        } catch (_) {
          message = '无法读取服务端最新记忆，草稿已保留。';
        }
      }
      if (mounted) setState(() => _error = message);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final latest = _latest;
    return PopScope(
      canPop: !_busy,
      child: Scaffold(
        appBar: AppBar(
          title: Text(_base == null ? '新增记忆' : '记忆详情'),
          actions: [
            if (_base != null)
              IconButton(
                tooltip: '删除记忆',
                icon: const Icon(Icons.delete_outline),
                onPressed: _busy || latest != null || _missing ? null : _delete,
              ),
          ],
        ),
        body: ListView(
          padding: const EdgeInsets.all(16),
          children: [
            TextField(
              controller: _text,
              minLines: 4,
              maxLines: 12,
              maxLength: _textLimit,
              readOnly: _busy,
              decoration: const InputDecoration(labelText: '记忆内容'),
            ),
            if (_missing) const Text('这条记忆已在服务端删除。'),
            if (latest != null) ...[
              const Text('这条记忆已被修改。对照下方的最新内容，确认后可继续编辑草稿。'),
              SelectableText(latest.text),
              TextButton(
                onPressed: () => setState(() {
                  _base = latest;
                  _latest = null;
                  _error = null;
                }),
                child: const Text('已核对，保留草稿'),
              ),
            ],
            if (_createUnconfirmed)
              const Text('新增结果未确认，请返回记忆列表核对后再操作。')
            else if (_error case final message?)
              Text(message),
            const SizedBox(height: 12),
            FilledButton(
              onPressed:
                  _busy || latest != null || _missing || _createUnconfirmed
                  ? null
                  : _save,
              child: Text(_busy ? '处理中…' : '保存'),
            ),
          ],
        ),
      ),
    );
  }
}
