import 'package:material_ui/material_ui.dart';

import '../../network/api.dart';
import 'habit_progress.dart';
import 'subagent_models.dart';

class SubagentHabits extends StatelessWidget {
  const SubagentHabits({
    super.key,
    required this.api,
    required this.subagentId,
    required this.habits,
    required this.reload,
  });

  final MuseApi api;
  final String subagentId;
  final List<SubagentHabit> habits;
  final Future<bool> Function() reload;

  Future<void> _open(BuildContext context, SubagentHabit? habit) async {
    final refresh = await showDialog<bool>(
      context: context,
      barrierDismissible: false,
      builder: (_) => _HabitDialog(
        api: api,
        path: '/api/habits/${Uri.encodeComponent(subagentId)}',
        habit: habit,
      ),
    );
    if (context.mounted && refresh == true) await reload();
  }

  @override
  Widget build(BuildContext context) => ExpansionTile(
    tilePadding: EdgeInsets.zero,
    title: Text('已归纳行为习惯（${habits.length}）'),
    children: [
      HabitProgress(
        api: api,
        path: '/api/habits/${Uri.encodeComponent(subagentId)}',
        reload: reload,
      ),
      for (final habit in habits)
        ListTile(
          contentPadding: EdgeInsets.zero,
          title: Text(habit.text, maxLines: 2, overflow: TextOverflow.ellipsis),
          subtitle: Text(habit.source == 'manual' ? '手动维护' : '自动归纳'),
          trailing: const Icon(Icons.chevron_right),
          onTap: () => _open(context, habit),
        ),
      ListTile(
        contentPadding: EdgeInsets.zero,
        leading: const Icon(Icons.add),
        title: const Text('新增习惯'),
        onTap: () => _open(context, null),
      ),
    ],
  );
}

class _HabitDialog extends StatefulWidget {
  const _HabitDialog({
    required this.api,
    required this.path,
    required this.habit,
  });

  final MuseApi api;
  final String path;
  final SubagentHabit? habit;

  @override
  State<_HabitDialog> createState() => _HabitDialogState();
}

class _HabitDialogState extends State<_HabitDialog> {
  static const _textLimit = 300;
  late String _draft = widget.habit?.text ?? '';
  bool _deleting = false;
  bool _busy = false;
  bool _refreshNeeded = false;
  String? _error;

  Future<void> _write() async {
    final text = _draft.trim();
    if (_busy ||
        _refreshNeeded ||
        (!_deleting && (text.isEmpty || text.length > _textLimit))) {
      return;
    }
    setState(() {
      _busy = true;
      _error = null;
    });
    final habit = widget.habit;
    try {
      if (habit == null) {
        await widget.api.post(widget.path, {'text': text});
      } else {
        final path = '${widget.path}/${Uri.encodeComponent(habit.id)}';
        if (_deleting) {
          await widget.api.delete(path);
        } else {
          await widget.api.patch(path, {'text': text});
        }
      }
      if (mounted) Navigator.pop(context, true);
    } catch (error) {
      _refreshNeeded =
          isWriteOutcomeUnknown(error) ||
          (error is ApiException && error.status == 404);
      _error = switch (error) {
        ApiException(status: 404) => '这条习惯已不可用，请关闭后刷新列表。',
        ApiException(status: 409) => '无法保存或删除，习惯可能已存在或达到上限。',
        _ when _refreshNeeded => '操作结果未确认，请关闭后核对列表。',
        _ => '操作失败，请检查内容后重试。',
      };
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final habit = widget.habit;
    final text = _draft.trim();
    final canSave =
        text.isNotEmpty && text.length <= _textLimit && text != habit?.text;
    final colors = Theme.of(context).colorScheme;
    return PopScope(
      canPop: !_busy,
      child: AlertDialog(
        scrollable: true,
        title: Text(
          _deleting
              ? '删除这条习惯？'
              : habit == null
              ? '新增习惯'
              : '行为习惯',
        ),
        content: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            if (_deleting)
              SelectableText(habit!.text)
            else
              TextFormField(
                initialValue: _draft,
                readOnly: _busy || _refreshNeeded,
                minLines: 3,
                maxLines: 6,
                maxLength: _textLimit,
                decoration: const InputDecoration(labelText: '习惯内容'),
                onChanged: (value) => setState(() => _draft = value),
              ),
            if (_error case final message?)
              Text(message, style: TextStyle(color: colors.error)),
          ],
        ),
        actions: [
          TextButton(
            onPressed: _busy
                ? null
                : () => Navigator.pop(context, _refreshNeeded),
            child: Text(_refreshNeeded ? '关闭并刷新' : '取消'),
          ),
          if (habit != null && !_deleting && !_refreshNeeded)
            TextButton(
              onPressed: _busy
                  ? null
                  : () => setState(() {
                      _deleting = true;
                      _error = null;
                    }),
              child: const Text('删除…'),
            ),
          FilledButton(
            style: _deleting
                ? FilledButton.styleFrom(
                    backgroundColor: colors.error,
                    foregroundColor: colors.onError,
                  )
                : null,
            onPressed: _busy || _refreshNeeded || (!_deleting && !canSave)
                ? null
                : _write,
            child: Text(
              _busy
                  ? '处理中…'
                  : _deleting
                  ? '删除'
                  : '保存',
            ),
          ),
        ],
      ),
    );
  }
}
