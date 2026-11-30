import 'package:material_ui/material_ui.dart';

import '../../network/api.dart';
import 'health_client.dart';
import 'health_editor.dart';
import 'health_fields.dart';
import 'health_record_page.dart';
import 'health_store.dart';

const healthKindIcons = <HealthKind, IconData>{
  HealthKind.body: Icons.monitor_weight_outlined,
  HealthKind.diet: Icons.restaurant_outlined,
  HealthKind.exercise: Icons.directions_walk,
  HealthKind.sleep: Icons.bedtime_outlined,
  HealthKind.water: Icons.water_drop_outlined,
  HealthKind.medication: Icons.medication_outlined,
  HealthKind.symptom: Icons.healing_outlined,
  HealthKind.chronic: Icons.monitor_heart_outlined,
};

class HealthPage extends StatefulWidget {
  const HealthPage({super.key, required this.store, required this.active});

  final HealthStore store;
  final bool active;

  @override
  State<HealthPage> createState() => _HealthPageState();
}

class _HealthPageState extends State<HealthPage> {
  String? _selectedId;
  HealthKind? _kind;
  DateTimeRange? _range;
  late Future<List<HealthRecord>> _records;
  late Future<Json> _profile;
  List<HealthRecord>? _lastRecords;

  @override
  void initState() {
    super.initState();
    _load();
    widget.store.addListener(_onChanged);
  }

  @override
  void dispose() {
    widget.store.removeListener(_onChanged);
    super.dispose();
  }

  @override
  void didUpdateWidget(HealthPage oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.active && !oldWidget.active) _load();
  }

  void _onChanged() {
    if (widget.active) setState(_load);
  }

  void _load() {
    _profile = widget.store.profile()..ignore();
    _loadRecords();
  }

  void _loadRecords() {
    final range = _range;
    String calendarDay(DateTime date) => DateTime.utc(
      date.year,
      date.month,
      date.day,
    ).toIso8601String().substring(0, 10);
    _records = widget.store.records(
      _kind,
      from: range == null ? null : calendarDay(range.start),
      // 日期选择器包含末日，服务端的 UTC 结束边界不包含当天。
      to: range == null
          ? null
          : calendarDay(
              DateTime.utc(range.end.year, range.end.month, range.end.day + 1),
            ),
    )..ignore();
  }

  Future<void> _pickRange() async {
    final range = await showDateRangePicker(
      context: context,
      firstDate: DateTime(1900),
      lastDate: DateTime(2100, 12, 31),
      initialDateRange: _range,
      helpText: '选择日期范围（UTC）',
      saveText: '应用',
    );
    if (mounted && range != null) _setRange(range);
  }

  void _setRange(DateTimeRange? range) {
    setState(() {
      _range = range;
      _selectedId = null;
      _lastRecords = null;
      _loadRecords();
    });
  }

  Future<void> _refresh() async {
    setState(_load);
    await Future.wait([
      _records,
      _profile,
    ]).then<void>((_) {}, onError: (Object _) {});
  }

  Future<void> _open(Widget page) async {
    final result = await Navigator.of(
      context,
    ).push<HealthWrite>(MaterialPageRoute(builder: (_) => page));
    if (!mounted || result == null) return;
    if (mounted && result == HealthWrite.uncertain) {
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(const SnackBar(content: Text(healthUncertainMessage)));
    }
  }

  void _filter(HealthKind? kind) {
    if (kind == _kind) return;
    setState(() {
      _kind = kind;
      _selectedId = null;
      _lastRecords = null;
      _loadRecords();
    });
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(
      title: const Text('健康记录'),
      actions: [
        FutureBuilder<Json>(
          future: _profile,
          builder: (context, snapshot) {
            final profile = snapshot.data;
            return IconButton(
              icon: const Icon(Icons.person_outline),
              tooltip: snapshot.hasError ? '健康档案读取失败，请刷新' : '健康档案',
              onPressed:
                  profile == null ||
                      snapshot.hasError ||
                      snapshot.connectionState != ConnectionState.done
                  ? null
                  : () => _open(
                      HealthEditor.profile(
                        onWriteSettled: widget.store.invalidate,
                        client: widget.store.client,
                        profile: profile,
                      ),
                    ),
            );
          },
        ),
        IconButton(
          onPressed: _refresh,
          icon: const Icon(Icons.refresh),
          tooltip: '刷新健康数据',
        ),
        TextButton.icon(
          onPressed: () => _open(
            HealthEditor.record(
              client: widget.store.client,
              initialKind: _kind,
              onWriteSettled: widget.store.invalidate,
            ),
          ),
          icon: const Icon(Icons.add),
          label: const Text('新增记录'),
        ),
      ],
    ),
    body: SafeArea(
      child: LayoutBuilder(
        builder: (context, constraints) {
          final split = constraints.maxWidth >= 720;
          final list = Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 840),
              child: Column(
                children: [
                  Padding(
                    padding: const EdgeInsets.fromLTRB(16, 10, 16, 8),
                    child: Row(
                      children: [
                        Expanded(
                          child: DropdownButtonFormField<String>(
                            initialValue: _kind?.name ?? '',
                            decoration: const InputDecoration(
                              labelText: '记录类别',
                            ),
                            items: [
                              const DropdownMenuItem(
                                value: '',
                                child: Text('全部记录'),
                              ),
                              for (final kind in HealthKind.values)
                                DropdownMenuItem(
                                  value: kind.name,
                                  child: Text(kind.label),
                                ),
                            ],
                            onChanged: (value) => _filter(
                              value == null || value.isEmpty
                                  ? null
                                  : HealthKind.values.byName(value),
                            ),
                          ),
                        ),
                        const SizedBox(width: 8),
                        IconButton.outlined(
                          onPressed: _pickRange,
                          tooltip: '按 UTC 日期筛选',
                          icon: const Icon(Icons.date_range),
                        ),
                      ],
                    ),
                  ),
                  if (_range case final range?)
                    InputChip(
                      label: Text(
                        '${MaterialLocalizations.of(context).formatCompactDate(range.start)} – ${MaterialLocalizations.of(context).formatCompactDate(range.end)} (UTC)',
                      ),
                      onDeleted: () => _setRange(null),
                      deleteButtonTooltipMessage: '清除日期筛选',
                    ),
                  Expanded(
                    child: FutureBuilder<List<HealthRecord>>(
                      key: ValueKey((_kind, _range)),
                      future: _records,
                      builder: (context, snapshot) {
                        if (snapshot.hasData) _lastRecords = snapshot.data;
                        final records = _lastRecords;
                        // 同一筛选刷新时保留阅读位置和上次成功读取的内容。
                        return RefreshIndicator(
                          onRefresh: _refresh,
                          child: ListView.builder(
                            key: PageStorageKey(
                              _kind?.name ?? 'all-health-records',
                            ),
                            physics: const AlwaysScrollableScrollPhysics(),
                            padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
                            itemCount: (records?.length ?? 0) + 1,
                            itemBuilder: (context, index) {
                              if (index == 0) {
                                return snapshot.hasError
                                    ? const ListTile(
                                        title: Text('记录读取失败，请刷新重试。'),
                                      )
                                    : snapshot.connectionState !=
                                          ConnectionState.done
                                    ? const LinearProgressIndicator()
                                    : records?.isEmpty == true
                                    ? const ListTile(title: Text('还没有这类健康记录'))
                                    : const SizedBox.shrink();
                              }
                              final record = records![index - 1];
                              final summary = healthRecordSummary(record);
                              return ListTile(
                                selected: split && _selectedId == record.id,
                                selectedTileColor: Theme.of(
                                  context,
                                ).colorScheme.secondaryContainer,
                                shape: RoundedRectangleBorder(
                                  borderRadius: BorderRadius.circular(16),
                                ),
                                leading: Icon(healthKindIcons[record.kind]),
                                title: Text(
                                  record.title,
                                  maxLines: 2,
                                  overflow: TextOverflow.ellipsis,
                                ),
                                subtitle: Text(
                                  [
                                    '${record.kind.label} · ${formatHealthRecordTime(context, record.occurredAt)}',
                                    if (summary.isNotEmpty) summary,
                                  ].join('\n'),
                                  maxLines: 2,
                                  overflow: TextOverflow.ellipsis,
                                ),
                                isThreeLine: summary.isNotEmpty,
                                trailing: split
                                    ? null
                                    : const Icon(Icons.chevron_right),
                                onTap: () {
                                  if (split) {
                                    setState(() => _selectedId = record.id);
                                  } else {
                                    _open(
                                      HealthRecordPage(
                                        store: widget.store,
                                        id: record.id,
                                      ),
                                    );
                                  }
                                },
                              );
                            },
                          ),
                        );
                      },
                    ),
                  ),
                ],
              ),
            ),
          );
          if (!split) return list;
          final selectedId = _selectedId;
          return Row(
            children: [
              SizedBox(width: 340, child: list),
              const VerticalDivider(width: 1),
              Expanded(
                child: selectedId == null
                    ? const Center(child: Text('选择一条健康记录查看详情'))
                    : HealthRecordPage(
                        key: ValueKey(selectedId),
                        store: widget.store,
                        id: selectedId,
                        onDeleted: () {
                          if (_selectedId == selectedId) {
                            setState(() => _selectedId = null);
                          }
                        },
                      ),
              ),
            ],
          );
        },
      ),
    ),
  );
}
