import 'package:material_ui/material_ui.dart';

import '../../network/api.dart';
import 'memory_page.dart';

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
        for (final field in _AssistantDocument.values)
          ListTile(
            leading: Icon(field.icon),
            title: Text(field.title),
            trailing: const Icon(Icons.chevron_right),
            onTap: () => Navigator.of(context).push<void>(
              MaterialPageRoute(
                builder: (_) => _AssistantDocumentPage(api: api, field: field),
              ),
            ),
          ),
      ],
    ),
  );
}

enum _AssistantDocument {
  soul('助手人设', Icons.smart_toy_outlined),
  user('我的资料', Icons.person_outline),
  instructions('助手指令', Icons.article_outlined);

  const _AssistantDocument(this.title, this.icon);
  final String title;
  final IconData icon;

  String get path =>
      this == instructions ? '/api/assistant/instructions' : '/api/profile';
  String get conflictCode => this == instructions
      ? 'INSTRUCTIONS_VERSION_CONFLICT'
      : 'PROFILE_VERSION_CONFLICT';

  Json patch(String text, String expected) => this == instructions
      ? {'instructions': text, 'expectedInstructions': expected}
      : {'field': name, 'text': text, 'expectedText': expected};
}

class _AssistantDocumentPage extends StatefulWidget {
  const _AssistantDocumentPage({required this.api, required this.field});

  final MuseApi api;
  final _AssistantDocument field;

  @override
  State<_AssistantDocumentPage> createState() => _AssistantDocumentPageState();
}

class _AssistantDocumentPageState extends State<_AssistantDocumentPage> {
  static const _limit = 20000;
  final _draft = TextEditingController();
  String? _base;
  String? _latest;
  String? _error;
  bool _editing = false;
  bool _busy = false;
  bool _checkRequired = false;

  @override
  void initState() {
    super.initState();
    _refresh();
  }

  @override
  void dispose() {
    _draft.dispose();
    super.dispose();
  }

  Future<String> _read() async =>
      (await widget.api.get(widget.field.path))[widget.field.name] as String;

  Future<void> _refresh() async {
    if (_busy) return;
    setState(() => _busy = true);
    try {
      final current = await _read();
      if (!mounted) return;
      _error = null;
      _checkRequired = false;
      if (_editing && current != _base) {
        _latest = current;
      } else {
        _base = current;
        _latest = null;
      }
    } catch (_) {
      _error = '读取失败，请重试。';
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  void _finish(String current) {
    _base = current;
    _editing = false;
    _latest = null;
    _error = null;
    _checkRequired = false;
  }

  Future<void> _save() async {
    final base = _base;
    final text = _draft.text;
    if (_busy ||
        _checkRequired ||
        _latest != null ||
        base == null ||
        text == base ||
        text.length > _limit) {
      return;
    }
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final result = await widget.api.patch(
        widget.field.path,
        widget.field.patch(text, base),
      );
      if (mounted) _finish(result[widget.field.name] as String);
    } catch (error) {
      final conflict =
          error is ApiException && error.code == widget.field.conflictCode;
      if (conflict || isWriteOutcomeUnknown(error)) {
        try {
          final current = await _read();
          if (!mounted) return;
          if (!conflict && current == text) {
            _finish(current);
          } else if (current != base || conflict) {
            _latest = current;
          } else {
            _error = '保存结果未确认，已核对服务端内容。';
          }
        } catch (_) {
          _checkRequired = true;
          _error = '无法核对服务端内容，草稿已保留。';
        }
      } else {
        _error = '保存失败，草稿已保留。';
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final base = _base;
    final latest = _latest;
    final colors = Theme.of(context).colorScheme;
    return PopScope(
      canPop: !_busy,
      child: Scaffold(
        appBar: AppBar(title: Text(widget.field.title)),
        body: base == null && _busy
            ? const Center(child: CircularProgressIndicator())
            : ListView(
                padding: const EdgeInsets.all(16),
                children: [
                  if (_editing) ...[
                    TextField(
                      controller: _draft,
                      readOnly: _busy,
                      minLines: 6,
                      maxLines: 14,
                      maxLength: _limit,
                      decoration: InputDecoration(
                        labelText: widget.field.title,
                        border: OutlineInputBorder(),
                      ),
                      onChanged: (_) => setState(() {}),
                    ),
                    if (latest != null) ...[
                      const Text('内容已在另一端修改。核对服务端最新版后，可以继续保存草稿。'),
                      const SizedBox(height: 8),
                      SelectableText(latest.isEmpty ? '服务端内容为空' : latest),
                      TextButton(
                        onPressed: () => setState(() {
                          _base = latest;
                          _latest = null;
                        }),
                        child: const Text('已核对，保留草稿'),
                      ),
                    ],
                    const SizedBox(height: 12),
                    OverflowBar(
                      spacing: 12,
                      children: [
                        TextButton(
                          onPressed: _busy
                              ? null
                              : () async {
                                  setState(() => _finish(latest ?? base!));
                                  await _refresh();
                                },
                          child: const Text('取消'),
                        ),
                        FilledButton(
                          onPressed:
                              _busy ||
                                  _checkRequired ||
                                  latest != null ||
                                  _draft.text == base ||
                                  _draft.text.length > _limit
                              ? null
                              : _save,
                          child: Text(_busy ? '处理中…' : '保存'),
                        ),
                      ],
                    ),
                  ] else if (base != null) ...[
                    SelectableText(base.isEmpty ? '尚未填写' : base),
                    const SizedBox(height: 16),
                    Align(
                      alignment: Alignment.centerLeft,
                      child: FilledButton(
                        onPressed: _busy
                            ? null
                            : () => setState(() {
                                _draft.text = base;
                                _editing = true;
                                _error = null;
                              }),
                        child: const Text('编辑'),
                      ),
                    ),
                  ],
                  if (_error case final message?) ...[
                    const SizedBox(height: 12),
                    Text(message, style: TextStyle(color: colors.error)),
                    if (base == null || _checkRequired || !_editing)
                      TextButton(
                        onPressed: _busy ? null : _refresh,
                        child: const Text('重新读取'),
                      ),
                  ],
                ],
              ),
      ),
    );
  }
}
