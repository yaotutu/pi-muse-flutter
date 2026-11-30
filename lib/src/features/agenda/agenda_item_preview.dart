import 'package:material_ui/material_ui.dart';

import '../../shared/business_ref_preview.dart';
import 'agenda_client.dart';
import 'agenda_controller.dart';
import 'agenda_models.dart';

Future<bool?> showAgendaItemPreview(
  BuildContext context, {
  required AgendaController agenda,
  required String itemId,
}) => showBusinessRefPreview(
  context,
  title: '日程预览',
  read: () => agenda.read(itemId),
  summary: _summary,
  errorMessage: agendaErrorMessage,
);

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
