import 'package:material_ui/material_ui.dart';

import 'agenda_models.dart';

Future<bool> confirmAgendaDeletion(
  BuildContext context,
  AgendaItem item,
) async =>
    await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('删除事项？'),
        content: Text('「${item.title}」及其提醒将被永久删除。'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('取消'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('删除'),
          ),
        ],
      ),
    ) ??
    false;
