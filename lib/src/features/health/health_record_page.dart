import 'package:material_ui/material_ui.dart';

import '../../network/api.dart';
import 'health_client.dart';
import 'health_editor.dart';
import 'health_fields.dart';
import 'health_store.dart';

/// 列表和聊天引用均按稳定 ID 读取同一个服务端记录。
class HealthRecordPage extends StatefulWidget {
  const HealthRecordPage({
    super.key,
    required this.store,
    required this.id,
    this.onDeleted,
  });

  final HealthStore store;
  final String id;
  final VoidCallback? onDeleted;

  @override
  State<HealthRecordPage> createState() => _HealthRecordPageState();
}

class _HealthRecordPageState extends State<HealthRecordPage> {
  late Future<HealthRecord> _record = widget.store.record(widget.id);
  bool _deleting = false;

  @override
  void initState() {
    super.initState();
    widget.store.addListener(_onChanged);
  }

  @override
  void dispose() {
    widget.store.removeListener(_onChanged);
    super.dispose();
  }

  HealthWrite? _change;
  String? _error;

  void _onChanged() {
    if (!_deleting) _reload();
  }

  void _reload() => setState(() {
    _record = widget.store.record(widget.id)..ignore();
  });

  Future<void> _edit(HealthRecord record) async {
    final result = await Navigator.of(context).push<HealthWrite>(
      MaterialPageRoute(
        builder: (_) => HealthEditor.record(
          client: widget.store.client,
          record: record,
          onWriteSettled: widget.store.invalidate,
        ),
      ),
    );
    if (!mounted || result == null) return;
    _change = result;
    _error = result == HealthWrite.uncertain ? healthUncertainMessage : null;
    setState(() {});
  }

  Future<void> _delete() async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('删除健康记录？'),
        content: const Text('删除后无法恢复。'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('取消'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('确认删除'),
          ),
        ],
      ),
    );
    if (!mounted || confirmed != true || _deleting) return;
    setState(() {
      _deleting = true;
      _error = null;
    });
    try {
      await widget.store.deleteRecord(widget.id);
      if (!mounted) return;
      final onDeleted = widget.onDeleted;
      if (onDeleted != null) {
        onDeleted();
      } else {
        Navigator.pop(context, HealthWrite.saved);
      }
    } catch (error) {
      if (!mounted) return;
      final uncertain = isWriteOutcomeUnknown(error);
      if (uncertain) _change = HealthWrite.uncertain;
      _error = uncertain ? healthUncertainMessage : '未能删除，请刷新后重试。';
      _deleting = false;
      if (uncertain) {
        _reload();
      } else {
        setState(() {});
      }
    }
  }

  @override
  Widget build(BuildContext context) => PopScope<HealthWrite>(
    canPop: widget.onDeleted != null || (!_deleting && _change == null),
    onPopInvokedWithResult: (didPop, _) {
      if (widget.onDeleted == null && !didPop && !_deleting) {
        Navigator.pop(context, _change);
      }
    },
    child: Scaffold(
      appBar: AppBar(
        automaticallyImplyLeading: widget.onDeleted == null,
        title: const Text('健康记录详情'),
      ),
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 640),
            child: FutureBuilder<HealthRecord>(
              future: _record,
              builder: (context, snapshot) {
                final record = snapshot.data;
                final error = snapshot.error;
                final ready =
                    snapshot.connectionState == ConnectionState.done &&
                    record != null;
                return ListView(
                  padding: const EdgeInsets.all(16),
                  children: [
                    if (_error case final message?) Text(message),
                    if (snapshot.connectionState != ConnectionState.done ||
                        _deleting)
                      const LinearProgressIndicator(),
                    if (error != null) ...[
                      Text(
                        error is ApiException && error.status == 404
                            ? '这条记录已不存在。'
                            : '无法读取健康记录。',
                      ),
                      OutlinedButton(
                        onPressed: _reload,
                        child: const Text('重新读取'),
                      ),
                    ],
                    if (record != null) ...[
                      Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Expanded(
                            child: Text(
                              record.title,
                              style: Theme.of(context).textTheme.headlineSmall,
                            ),
                          ),
                          IconButton(
                            tooltip: '编辑记录',
                            icon: const Icon(Icons.edit_outlined),
                            onPressed: ready && !_deleting
                                ? () => _edit(record)
                                : null,
                          ),
                          PopupMenuButton<bool>(
                            tooltip: '更多记录操作',
                            enabled: ready && !_deleting,
                            onSelected: (_) => _delete(),
                            itemBuilder: (_) => const [
                              PopupMenuItem(value: true, child: Text('删除记录')),
                            ],
                          ),
                        ],
                      ),
                      Text(
                        '${record.kind.label} · ${formatHealthRecordTime(context, record.occurredAt)}',
                      ),
                      const SizedBox(height: 16),
                      for (final field in healthDetailFields[record.kind]!)
                        if (record.details[field.key] case final Object value)
                          ListTile(
                            contentPadding: EdgeInsets.zero,
                            title: SelectableText(
                              field.display(value),
                              style: Theme.of(context).textTheme.titleLarge,
                            ),
                            subtitle: Text(field.label),
                          ),
                      if (record.details['resolved'] case final bool resolved)
                        ListTile(
                          contentPadding: EdgeInsets.zero,
                          title: const Text('症状状态'),
                          subtitle: Text(resolved ? '已缓解' : '未缓解'),
                        ),
                      if (record.details['relatedRecordId']
                          case final String relatedId)
                        ListTile(
                          contentPadding: EdgeInsets.zero,
                          title: const Text('查看关联饮食或运动记录'),
                          trailing: const Icon(Icons.chevron_right),
                          onTap: () => Navigator.of(context).push(
                            MaterialPageRoute(
                              builder: (_) => HealthRecordPage(
                                store: widget.store,
                                id: relatedId,
                              ),
                            ),
                          ),
                        ),
                    ],
                  ],
                );
              },
            ),
          ),
        ),
      ),
    ),
  );
}
