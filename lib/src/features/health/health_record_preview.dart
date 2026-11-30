import 'package:material_ui/material_ui.dart';

import '../../network/api.dart';
import '../../shared/business_ref_preview.dart';
import 'health_client.dart';
import 'health_fields.dart';

Future<bool?> showHealthRecordPreview(
  BuildContext context, {
  required HealthClient client,
  required String recordId,
}) => showBusinessRefPreview(
  context,
  title: '健康记录预览',
  read: () => client.record(recordId),
  summary: _summary,
  errorMessage: (error) => _missing(error) ? '这条记录已不存在。' : '无法读取健康记录。',
  canRetry: (error) => !_missing(error),
);

bool _missing(Object error) => error is ApiException && error.status == 404;

Widget _summary(BuildContext context, HealthRecord record) {
  final summary = healthRecordSummary(record);
  return Column(
    mainAxisSize: MainAxisSize.min,
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Text(
        record.title,
        style: Theme.of(context).textTheme.titleMedium,
        maxLines: 3,
        overflow: TextOverflow.ellipsis,
      ),
      const SizedBox(height: 4),
      Text(
        '${record.kind.label} · ${formatHealthRecordTime(context, record.occurredAt)}',
      ),
      if (summary.isNotEmpty) ...[
        const SizedBox(height: 8),
        Text(summary, maxLines: 2, overflow: TextOverflow.ellipsis),
      ],
    ],
  );
}
