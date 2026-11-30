import 'package:material_ui/material_ui.dart';

import '../../network/api.dart';
import 'health_client.dart';
import 'health_fields.dart';

/// 结果不明时关闭写入口并交由上层回读，避免重复提交新记录。

class HealthEditor extends StatefulWidget {
  const HealthEditor.profile({
    super.key,
    required this.client,
    this.onWriteSettled,
    required this.profile,
  }) : record = null,
       initialKind = null;

  const HealthEditor.record({
    super.key,
    required this.client,
    this.onWriteSettled,
    this.record,
    this.initialKind,
  }) : profile = null;

  final HealthClient client;
  final VoidCallback? onWriteSettled;
  final Json? profile;
  final HealthRecord? record;
  final HealthKind? initialKind;

  @override
  State<HealthEditor> createState() => _HealthEditorState();
}

class _HealthEditorState extends State<HealthEditor> {
  final _form = GlobalKey<FormState>();
  final _controllers = <String, TextEditingController>{};
  late var _kind = widget.record?.kind ?? widget.initialKind ?? HealthKind.body;
  late var _occurredAt = widget.record?.occurredAt.toLocal() ?? DateTime.now();
  late String? _status = widget.record?.details['status'] as String?;
  late bool? _resolved = widget.record?.details['resolved'] as bool?;
  late String? _relatedId =
      widget.record?.details['relatedRecordId'] as String?;
  String? _relatedTitle;
  bool _saving = false;
  String? _error;
  bool _conflict = false;

  bool get _isProfile => widget.profile != null;
  List<HealthField> get _fields =>
      _isProfile ? healthProfileFields : healthDetailFields[_kind]!;

  TextEditingController _controller(String key, String initial) =>
      _controllers.putIfAbsent(key, () => TextEditingController(text: initial));

  @override
  void dispose() {
    for (final controller in _controllers.values) {
      controller.dispose();
    }
    super.dispose();
  }

  Future<void> _pickDate() async {
    final date = await showDatePicker(
      context: context,
      initialDate: _occurredAt,
      firstDate: DateTime(1),
      lastDate: DateTime(9999, 12, 31),
    );
    if (!mounted || date == null) return;
    setState(
      () => _occurredAt = DateTime(
        date.year,
        date.month,
        date.day,
        _occurredAt.hour,
        _occurredAt.minute,
        _occurredAt.second,
        _occurredAt.millisecond,
        _occurredAt.microsecond,
      ),
    );
  }

  Future<void> _pickTime() async {
    final time = await showTimePicker(
      context: context,
      initialTime: TimeOfDay.fromDateTime(_occurredAt),
    );
    if (!mounted || time == null) return;
    setState(
      () => _occurredAt = DateTime(
        _occurredAt.year,
        _occurredAt.month,
        _occurredAt.day,
        time.hour,
        time.minute,
      ),
    );
  }

  Future<void> _pickRelated() async {
    final choices = Future.wait([
      widget.client.records(HealthKind.diet),
      widget.client.records(HealthKind.exercise),
    ]);
    choices.ignore();
    final selected = await showDialog<HealthRecord>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('关联饮食或运动记录'),
        content: SizedBox(
          width: 480,
          height: 320,
          child: FutureBuilder<List<List<HealthRecord>>>(
            future: choices,
            builder: (context, snapshot) {
              if (snapshot.hasError) return const Text('读取失败，请关闭后重试。');
              if (!snapshot.hasData) {
                return const Center(child: CircularProgressIndicator());
              }
              final records = snapshot.data!.expand((batch) => batch).toList()
                ..sort((a, b) => b.occurredAt.compareTo(a.occurredAt));
              if (records.isEmpty) return const Text('还没有饮食或运动记录。');
              return ListView.builder(
                itemCount: records.length,
                itemBuilder: (context, index) {
                  final record = records[index];
                  return ListTile(
                    title: Text(record.title),
                    subtitle: Text(
                      '${record.kind.label} · ${MaterialLocalizations.of(context).formatCompactDate(record.occurredAt.toLocal())}',
                    ),
                    onTap: () => Navigator.pop(context, record),
                  );
                },
              );
            },
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('取消'),
          ),
        ],
      ),
    );
    if (!mounted || selected == null) return;
    setState(() {
      _relatedId = selected.id;
      _relatedTitle = selected.title;
    });
  }

  Future<void> _save() async {
    if (_saving || _conflict || !_form.currentState!.validate()) return;
    FocusScope.of(context).unfocus();
    setState(() {
      _saving = true;
      _error = null;
    });
    final onWriteSettled = widget.onWriteSettled;
    var wrote = false;
    var result = HealthWrite.saved;
    final values = <String, dynamic>{};
    final original = widget.profile ?? widget.record?.details ?? {};
    try {
      // 记录详情为完整替换，保留此版本不认识的服务端字段。
      if (!_isProfile) values.addAll(original);
      for (final field in _fields) {
        final value = field.parse(
          field.input == HealthInput.status
              ? _status ?? ''
              : _controllers[field.key]!.text,
        );
        if (_isProfile) {
          if (value != original[field.key]) values[field.key] = value;
        } else if (value != null) {
          values[field.key] = value;
        } else {
          values.remove(field.key);
        }
      }
      if (!_isProfile && _kind == HealthKind.symptom) {
        if (_resolved != null) {
          values['resolved'] = _resolved;
        } else {
          values.remove('resolved');
        }
        if (_relatedId == null) {
          values.remove('relatedRecordId');
        } else {
          values['relatedRecordId'] = _relatedId;
        }
      }
      if (_isProfile) {
        if (values.isNotEmpty) {
          await widget.client.updateProfile(values);
          wrote = true;
        }
      } else {
        await widget.client.saveRecord(
          original: widget.record,
          kind: _kind,
          title: _controllers['title']!.text.trim(),
          occurredAt: _occurredAt,
          details: values,
        );
        wrote = true;
      }
    } catch (error) {
      if (!isWriteOutcomeUnknown(error)) {
        final conflict = isHealthRecordConflict(error);
        if (conflict) onWriteSettled?.call();
        if (mounted) {
          setState(() {
            _saving = false;
            _conflict = conflict;
            _error = _conflict
                ? '这条记录已被修改，草稿仍保留。请复制需要的内容，再返回并打开最新记录。'
                : '保存未完成，请检查填写内容或连接后重试。';
          });
        }
        return;
      }
      result = HealthWrite.uncertain;
    }
    if (wrote || result == HealthWrite.uncertain) onWriteSettled?.call();
    if (mounted) Navigator.pop(context, result);
  }

  Widget _field(HealthField field) {
    final original = (widget.profile ?? widget.record?.details)?[field.key];
    final input = field.input;
    if (input == HealthInput.status) {
      return DropdownButtonFormField<String>(
        initialValue: _status ?? '',
        decoration: InputDecoration(labelText: field.label),
        items: [
          const DropdownMenuItem(value: '', child: Text('未设置')),
          for (final entry in healthStatuses.entries)
            DropdownMenuItem(value: entry.key, child: Text(entry.value)),
        ],
        onChanged: _saving ? null : (value) => setState(() => _status = value),
      );
    }
    return TextFormField(
      key: ValueKey(field.key),
      controller: _controller(
        field.key,
        original == null ? '' : field.display(original),
      ),
      enabled: !_saving,
      decoration: InputDecoration(labelText: field.label),
      maxLength: field.maxLength,
      maxLines: input == HealthInput.notes ? 3 : 1,
      keyboardType: switch (input) {
        HealthInput.number || HealthInput.percentage =>
          const TextInputType.numberWithOptions(decimal: true),
        HealthInput.severity => TextInputType.number,
        HealthInput.date => TextInputType.datetime,
        HealthInput.notes => TextInputType.multiline,
        _ => TextInputType.text,
      },
      validator: (text) {
        try {
          field.parse(text ?? '');
          return null;
        } on FormatException catch (error) {
          return error.message;
        }
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final local = MaterialLocalizations.of(context);
    return PopScope(
      canPop: !_saving,
      child: Scaffold(
        appBar: AppBar(
          title: Text(
            _isProfile
                ? '编辑健康档案'
                : widget.record == null
                ? '新增健康记录'
                : '编辑健康记录',
          ),
        ),
        bottomNavigationBar: SafeArea(
          top: false,
          child: Align(
            alignment: Alignment.center,
            heightFactor: 1,
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 640),
              child: Padding(
                padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.end,
                  children: [
                    TextButton(
                      onPressed: _saving ? null : () => Navigator.pop(context),
                      child: const Text('取消'),
                    ),
                    const SizedBox(width: 8),
                    FilledButton(
                      onPressed: _saving || _conflict ? null : _save,
                      child: Text(_saving ? '正在保存…' : '保存'),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
        body: SafeArea(
          child: Align(
            alignment: Alignment.topCenter,
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 640),
              child: Form(
                key: _form,
                child: SingleChildScrollView(
                  padding: const EdgeInsets.all(16),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      if (!_isProfile) ...[
                        if (widget.record == null)
                          DropdownButtonFormField<HealthKind>(
                            initialValue: _kind,
                            decoration: const InputDecoration(labelText: '类别'),
                            items: [
                              for (final kind in HealthKind.values)
                                DropdownMenuItem(
                                  value: kind,
                                  child: Text(kind.label),
                                ),
                            ],
                            onChanged: _saving
                                ? null
                                : (value) => setState(() => _kind = value!),
                          )
                        else
                          Text('类别：${_kind.label}'),
                        const SizedBox(height: 12),
                        TextFormField(
                          controller: _controller(
                            'title',
                            widget.record?.title ?? '',
                          ),
                          enabled: !_saving,
                          decoration: const InputDecoration(
                            labelText: '标题（必填）',
                          ),
                          maxLength: 200,
                          validator: (value) =>
                              value == null || value.trim().isEmpty
                              ? '请输入标题'
                              : null,
                        ),
                        Wrap(
                          spacing: 8,
                          children: [
                            OutlinedButton.icon(
                              onPressed: _saving ? null : _pickDate,
                              icon: const Icon(Icons.calendar_today),
                              label: Text(local.formatCompactDate(_occurredAt)),
                            ),
                            OutlinedButton.icon(
                              onPressed: _saving ? null : _pickTime,
                              icon: const Icon(Icons.schedule),
                              label: Text(
                                local.formatTimeOfDay(
                                  TimeOfDay.fromDateTime(_occurredAt),
                                ),
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 12),
                      ],
                      for (final field in _fields)
                        Padding(
                          padding: const EdgeInsets.only(bottom: 12),
                          child: _field(field),
                        ),
                      if (!_isProfile && _kind == HealthKind.symptom) ...[
                        DropdownButtonFormField<String>(
                          initialValue: _resolved?.toString() ?? '',
                          decoration: const InputDecoration(labelText: '症状状态'),
                          items: const [
                            DropdownMenuItem(value: '', child: Text('未设置')),
                            DropdownMenuItem(
                              value: 'false',
                              child: Text('未缓解'),
                            ),
                            DropdownMenuItem(value: 'true', child: Text('已缓解')),
                          ],
                          onChanged: _saving
                              ? null
                              : (value) => setState(() {
                                  _resolved = value == null || value.isEmpty
                                      ? null
                                      : value == 'true';
                                }),
                        ),
                        Wrap(
                          spacing: 8,
                          children: [
                            OutlinedButton(
                              onPressed: _saving ? null : _pickRelated,
                              child: Text(
                                _relatedTitle ??
                                    (_relatedId == null ? '关联饮食或运动' : '更换关联记录'),
                              ),
                            ),
                            if (_relatedId != null)
                              TextButton(
                                onPressed: _saving
                                    ? null
                                    : () => setState(() {
                                        _relatedId = null;
                                        _relatedTitle = null;
                                      }),
                                child: const Text('移除关联'),
                              ),
                          ],
                        ),
                      ],
                      if (_error case final error?)
                        Text(
                          error,
                          style: TextStyle(
                            color: Theme.of(context).colorScheme.error,
                          ),
                        ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
