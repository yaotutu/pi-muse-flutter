import 'package:material_ui/material_ui.dart';

import 'agenda_client.dart';
import 'agenda_controller.dart';
import 'agenda_models.dart';

/// 在当前页面预览事项。只有选择「查看详情」才返回 true。
Future<bool?> showAgendaItemPreview(
  BuildContext context, {
  required AgendaController agenda,
  required String itemId,
}) => showDialog<bool>(
  context: context,
  builder: (_) => _AgendaItemPreview(agenda: agenda, itemId: itemId),
);

class _AgendaItemPreview extends StatefulWidget {
  const _AgendaItemPreview({required this.agenda, required this.itemId});

  final AgendaController agenda;
  final String itemId;

  @override
  State<_AgendaItemPreview> createState() => _AgendaItemPreviewState();
}

class _AgendaItemPreviewState extends State<_AgendaItemPreview> {
  late Future<AgendaItem> _read = widget.agenda.read(widget.itemId);

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<AgendaItem>(
      future: _read,
      builder: (context, snapshot) {
        final loaded = snapshot.connectionState == ConnectionState.done;
        final item = loaded ? snapshot.data : null;
        return AlertDialog(
          title: const Text('日程预览'),
          constraints: const BoxConstraints(maxWidth: 440),
          scrollable: true,
          content: item != null
              ? _summary(context, item)
              : loaded
              ? Text(agendaErrorMessage(snapshot.error!))
              : const Text('正在读取事项…', semanticsLabel: '正在读取事项'),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(context).pop(),
              child: const Text('关闭'),
            ),
            if (item != null)
              FilledButton(
                onPressed: () => Navigator.of(context).pop(true),
                child: const Text('查看详情'),
              )
            else if (loaded)
              FilledButton(
                onPressed: () => setState(() {
                  _read = widget.agenda.read(widget.itemId);
                }),
                child: const Text('重试'),
              ),
          ],
        );
      },
    );
  }

  Widget _summary(BuildContext context, AgendaItem item) {
    final theme = Theme.of(context);
    final schedule = item.schedule?.moment;
    final due = item.due?.moment;
    final notes = item.notes?.trim();
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          item.title,
          style: theme.textTheme.titleMedium,
          maxLines: 3,
          overflow: TextOverflow.ellipsis,
        ),
        const SizedBox(height: 4),
        Text(
          item.completed ? '已完成' : '待完成',
          style: theme.textTheme.labelLarge?.copyWith(
            color: theme.colorScheme.primary,
          ),
        ),
        const SizedBox(height: 12),
        Text(
          schedule == null
              ? '未安排时间'
              : '安排：${formatAgendaMoment(context, schedule)}',
        ),
        if (due != null) Text('截止：${formatAgendaMoment(context, due)}'),
        if (notes != null && notes.isNotEmpty) ...[
          const SizedBox(height: 8),
          Text(notes, maxLines: 3, overflow: TextOverflow.ellipsis),
        ],
      ],
    );
  }
}
