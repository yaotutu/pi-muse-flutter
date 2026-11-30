import 'package:material_ui/material_ui.dart';

import 'health_client.dart';

enum HealthInput { text, notes, number, severity, percentage, date, status }

/// 表单和详情共享字段定义，避免单位、状态及校验不一致。
class HealthField {
  const HealthField(this.key, this.label, this.input);

  final String key;
  final String label;
  final HealthInput input;

  int? get maxLength => switch (input) {
    HealthInput.text => 200,
    HealthInput.notes => 4000,
    HealthInput.date => 10,
    _ => null,
  };

  Object? parse(String raw) {
    final text = raw.trim();
    if (text.isEmpty) return null;
    switch (input) {
      case HealthInput.percentage:
      case HealthInput.number:
        final number = double.tryParse(text);
        if (number == null || !number.isFinite || number <= 0) {
          throw const FormatException('请输入大于 0 的数值');
        }
        if (input == HealthInput.percentage && number > 100) {
          throw const FormatException('请输入大于 0 且不超过 100 的数值');
        }
        return number;
      case HealthInput.severity:
        final number = int.tryParse(text);
        if (number == null || number < 1 || number > 10) {
          throw const FormatException('请输入 1 到 10 的整数');
        }
        return number;
      case HealthInput.date:
        final date = DateTime.tryParse(text);
        if (!RegExp(r'^\d{4}-\d{2}-\d{2}$').hasMatch(text) ||
            date == null ||
            date.toIso8601String().substring(0, 10) != text) {
          throw const FormatException('请输入有效日期（YYYY-MM-DD）');
        }
        return text;
      case HealthInput.status:
        if (!healthStatuses.containsKey(text)) {
          throw const FormatException('请选择有效状态');
        }
        return text;
      case HealthInput.text:
      case HealthInput.notes:
        if (text.length > maxLength!) {
          throw FormatException('最多输入 $maxLength 个字符');
        }
        return text;
    }
  }

  String display(Object value) => switch (value) {
    final String status when input == HealthInput.status =>
      healthStatuses[status] ?? status,
    final double number when number == number.truncateToDouble() =>
      number.toStringAsFixed(0),
    _ => value.toString(),
  };
}

const healthStatuses = {'active': '持续中', 'resolved': '已缓解'};
const _notes = HealthField('notes', '备注', HealthInput.notes);
const _duration = HealthField('durationMinutes', '时长（分钟）', HealthInput.number);

const healthProfileFields = [
  HealthField('birthDate', '出生日期（YYYY-MM-DD）', HealthInput.date),
  HealthField('heightCm', '身高（厘米）', HealthInput.number),
  _notes,
];

const healthDetailFields = <HealthKind, List<HealthField>>{
  HealthKind.body: [
    HealthField('bodyFatPercent', '体脂率（%）', HealthInput.percentage),
    HealthField('weightKg', '体重（公斤）', HealthInput.number),
    HealthField('systolicMmHg', '收缩压（mmHg）', HealthInput.number),
    HealthField('diastolicMmHg', '舒张压（mmHg）', HealthInput.number),
    HealthField('heartRateBpm', '心率（次/分钟）', HealthInput.number),
  ],
  HealthKind.diet: [
    HealthField('caloriesKcal', '热量（千卡）', HealthInput.number),
    _notes,
  ],
  HealthKind.exercise: [
    _duration,
    HealthField('distanceKm', '距离（公里）', HealthInput.number),
    _notes,
  ],
  HealthKind.sleep: [_duration, _notes],
  HealthKind.water: [HealthField('volumeMl', '饮水量（毫升）', HealthInput.number)],
  HealthKind.medication: [HealthField('dose', '剂量', HealthInput.text), _notes],
  HealthKind.symptom: [
    HealthField('severity', '严重程度（1–10）', HealthInput.severity),
    _notes,
  ],
  HealthKind.chronic: [HealthField('status', '状态', HealthInput.status), _notes],
};

const _summaryUnits = {
  'bodyFatPercent': '%',
  'weightKg': ' kg',
  'systolicMmHg': ' mmHg',
  'diastolicMmHg': ' mmHg',
  'heartRateBpm': ' 次/分钟',
  'caloriesKcal': ' kcal',
  'durationMinutes': ' 分钟',
  'distanceKm': ' km',
  'volumeMl': ' mL',
  'severity': '/10',
};

String healthRecordSummary(HealthRecord record) {
  final fields = healthDetailFields[record.kind]!;
  return [
    for (final field in fields)
      if (field.key != 'notes')
        if (record.details[field.key] case final Object value)
          '${field.display(value)}${_summaryUnits[field.key] ?? ''}',
  ].take(2).join(' · ');
}

String formatHealthRecordTime(BuildContext context, DateTime value) {
  final local = MaterialLocalizations.of(context);
  final date = value.toLocal();
  return '${local.formatCompactDate(date)} ${local.formatTimeOfDay(TimeOfDay.fromDateTime(date))}';
}
