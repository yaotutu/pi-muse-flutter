import 'package:flutter/semantics.dart' show CustomSemanticsAction;
import 'package:material_ui/material_ui.dart';

import 'agenda_calendar.dart';
import 'agenda_calendar_view.dart';
import 'agenda_controller.dart';
import 'agenda_delete_dialog.dart';
import 'agenda_models.dart';

/// 日视图按时间点排序，周和月视图按自然日合并同一事项的标记。
class AgendaList extends StatelessWidget {
  const AgendaList({
    super.key,
    required this.agenda,
    required this.days,
    required this.weekDays,
    required this.weekHeaders,
    required this.weekScroll,
    required this.showCreate,
    required this.onOpen,
  });

  final AgendaController agenda;
  final Map<DateTime, List<AgendaDayItem>> days;
  final List<DateTime> weekDays;
  final Map<DateTime, GlobalKey> weekHeaders;
  final ScrollController weekScroll;
  final bool showCreate;
  final ValueChanged<AgendaItem> onOpen;

  static const _physics = AlwaysScrollableScrollPhysics();

  EdgeInsets get _padding =>
      EdgeInsets.fromLTRB(12, 4, 12, showCreate ? 88 : 24);

  @override
  Widget build(BuildContext context) {
    if (agenda.error case final error? when agenda.items.isEmpty) {
      return ListView(
        physics: _physics,
        padding: _padding,
        children: [
          Text(error, textAlign: TextAlign.center),
          Center(
            child: OutlinedButton(
              onPressed: agenda.refresh,
              child: const Text('重试'),
            ),
          ),
        ],
      );
    }
    if (agenda.loading && agenda.items.isEmpty && weekDays.isEmpty) {
      return const Center(child: CircularProgressIndicator());
    }
    if (agenda.searching || agenda.showUndated) {
      final items = agenda.searching
          ? agenda.items
          : agenda.items.where(isUndatedAgendaItem).toList();
      if (items.isEmpty) {
        return _empty(context, agenda.searching ? '没有符合条件的事项' : '没有未安排的事项');
      }
      return ListView.separated(
        physics: _physics,
        padding: _padding,
        itemCount: items.length,
        separatorBuilder: (_, _) => const Divider(height: 1, indent: 16),
        itemBuilder: (context, index) => _tile(items[index]),
      );
    }
    if (weekDays.isNotEmpty) return _buildWeek(context);
    final entries = _entries(agenda.selectedDay);
    if (entries.isEmpty) return _empty(context, '这一天没有事项');
    final header =
        '${agendaDateLabel(agenda.selectedDay)} · ${agendaWeekday(agenda.selectedDay)}';
    if (agenda.view == AgendaView.day) {
      return _buildTimeline(context, header, entries);
    }
    return ListView(
      key: PageStorageKey((agenda.view, agenda.selectedDay)),
      physics: _physics,
      padding: _padding,
      children: [
        _heading(context, header),
        for (final entry in entries) _tile(entry.item, points: entry.points),
      ],
    );
  }

  List<AgendaDayItem> _entries(DateTime day) => [
    for (final entry in days[day] ?? const <AgendaDayItem>[])
      if (agenda.scope == AgendaScope.all || !entry.item.completed) entry,
  ];

  Widget _buildWeek(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return SingleChildScrollView(
      key: PageStorageKey(('agenda-week', agenda.visibleRange.start)),
      controller: weekScroll,
      physics: _physics,
      padding: _padding,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (agenda.loading && agenda.items.isEmpty)
            const LinearProgressIndicator(),
          for (final day in weekDays)
            if (_entries(day) case final entries
                when entries.isNotEmpty || day == agenda.selectedDay)
              Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  _heading(
                    context,
                    '${agendaWeekday(day)}  ${agendaDateLabel(day)}',
                    key: weekHeaders[day],
                    color: day == agenda.selectedDay ? colors.primary : null,
                  ),
                  for (final entry in entries)
                    _tile(entry.item, points: entry.points),
                  if (entries.isEmpty && !agenda.loading)
                    Padding(
                      padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
                      child: Text(
                        '这一天没有事项',
                        style: TextStyle(color: colors.onSurfaceVariant),
                      ),
                    ),
                  const Divider(height: 1),
                ],
              ),
        ],
      ),
    );
  }

  Widget _buildTimeline(
    BuildContext context,
    String header,
    List<AgendaDayItem> entries,
  ) {
    final points = [
      for (final entry in entries)
        for (final point in entry.points) (item: entry.item, point: point),
    ]..sort((a, b) => compareAgendaDayPoints(a.point, b.point));
    final allDay = points.where((entry) => entry.point.time == null);
    final timed = points.where((entry) => entry.point.time != null);
    return ListView(
      key: PageStorageKey(('agenda-day', agenda.selectedDay)),
      physics: _physics,
      padding: _padding,
      children: [
        _heading(context, header),
        if (allDay.isNotEmpty) _heading(context, '全天'),
        for (final (index, entry) in allDay.indexed)
          _tile(entry.item, points: [entry.point], occurrence: index),
        if (timed.isNotEmpty) _heading(context, '按时间'),
        for (final (index, entry) in timed.indexed)
          _tile(entry.item, points: [entry.point], occurrence: index),
      ],
    );
  }

  Widget _heading(
    BuildContext context,
    String text, {
    Key? key,
    Color? color,
  }) => Padding(
    key: key,
    padding: const EdgeInsets.fromLTRB(16, 12, 16, 4),
    child: Semantics(
      header: true,
      child: Text(
        text,
        style: Theme.of(context).textTheme.titleSmall?.copyWith(color: color),
      ),
    ),
  );

  Widget _empty(BuildContext context, String message) => ListView(
    physics: _physics,
    padding: _padding,
    children: [
      Padding(
        padding: const EdgeInsets.all(16),
        child: Text(
          message,
          textAlign: TextAlign.center,
          style: TextStyle(
            color: Theme.of(context).colorScheme.onSurfaceVariant,
          ),
        ),
      ),
    ],
  );

  Widget _tile(
    AgendaItem item, {
    List<AgendaDayPoint>? points,
    int? occurrence,
  }) => _AgendaItemTile(
    key: ValueKey((
      item.id,
      points?.firstOrNull?.kind,
      points?.firstOrNull?.time,
      occurrence,
    )),
    item: item,
    points: points,
    agenda: agenda,
    onOpen: () => onOpen(item),
    onTogglePinned: () => agenda.setPinned(item, !item.pinned),
  );
}

class _AgendaItemTile extends StatefulWidget {
  const _AgendaItemTile({
    super.key,
    required this.item,
    required this.points,
    required this.onOpen,
    required this.agenda,
    required this.onTogglePinned,
  });

  final AgendaItem item;
  final List<AgendaDayPoint>? points;
  final VoidCallback onOpen;
  final AgendaController agenda;
  final VoidCallback onTogglePinned;

  @override
  State<_AgendaItemTile> createState() => _AgendaItemTileState();
}

class _AgendaItemTileState extends State<_AgendaItemTile> {
  static const _actionWidth = 144.0;
  double _offset = 0;
  bool _dragging = false;
  bool _busy = false;

  AgendaItem get item => widget.item;
  String get _completionLabel => item.completed ? '恢复为未完成' : '标记完成';

  void _close() {
    if (_offset != 0) setState(() => _offset = 0);
  }

  Future<void> _act({required bool delete}) async {
    if (_busy) return;
    setState(() {
      _busy = true;
      _offset = 0;
    });
    try {
      final agenda = widget.agenda;
      final target = item;
      if (delete) {
        if (!await confirmAgendaDeletion(context, target) || !mounted) return;
        await agenda.deleteItem(target.id);
      } else {
        await agenda.setCompleted(target, !target.completed);
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Widget _action({
    required bool delete,
    required Color background,
    required Color foreground,
  }) => SizedBox(
    width: _actionWidth,
    child: TextButton.icon(
      onPressed: _busy ? null : () => _act(delete: delete),
      style: TextButton.styleFrom(
        backgroundColor: background,
        foregroundColor: foreground,
        shape: const RoundedRectangleBorder(),
      ),
      icon: Icon(
        delete
            ? Icons.delete_outline
            : item.completed
            ? Icons.undo
            : Icons.check,
      ),
      label: Text(delete ? '删除' : _completionLabel),
    ),
  );

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final style = theme.textTheme.bodySmall?.copyWith(
      color: colors.onSurfaceVariant,
    );
    final datePoints = widget.points;
    final details = datePoints == null ? _details(context) : const <String>[];
    final notes = item.notes?.trim();
    final tile = ListTile(
      title: Text(
        item.title,
        maxLines: 2,
        overflow: TextOverflow.ellipsis,
        style: theme.textTheme.bodyLarge?.copyWith(
          decoration: item.completed ? TextDecoration.lineThrough : null,
          color: item.completed ? colors.onSurfaceVariant : colors.onSurface,
        ),
      ),
      subtitle:
          datePoints == null &&
              details.isEmpty &&
              (notes == null || notes.isEmpty)
          ? null
          : Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                if (datePoints != null)
                  Wrap(
                    spacing: 10,
                    runSpacing: 2,
                    children: [
                      for (final point in datePoints)
                        Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(
                              agendaDayIcon(point.kind),
                              size: 14,
                              color: agendaDayColor(point.kind, colors),
                            ),
                            const SizedBox(width: 4),
                            Text(_caption(context, point), style: style),
                          ],
                        ),
                    ],
                  ),
                for (final line in details) Text(line, style: style),
                if (notes != null && notes.isNotEmpty && datePoints == null)
                  Text(
                    notes,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: style,
                  ),
              ],
            ),
      trailing: IconButton(
        tooltip: item.pinned ? '取消置顶' : '置顶',
        icon: Icon(
          item.pinned ? Icons.push_pin : Icons.push_pin_outlined,
          size: 20,
          color: item.pinned ? colors.primary : colors.onSurfaceVariant,
        ),
        onPressed: widget.onTogglePinned,
      ),
      onTap: () {
        if (_offset != 0) {
          _close();
        } else {
          widget.onOpen();
        }
      },
    );
    return TapRegion(
      onTapOutside: (_) => _close(),
      child: GestureDetector(
        onHorizontalDragStart: _busy
            ? null
            : (_) => setState(() => _dragging = true),
        onHorizontalDragUpdate: _busy
            ? null
            : (details) => setState(() {
                _offset = (_offset + details.delta.dx).clamp(
                  -_actionWidth,
                  _actionWidth,
                );
              }),
        onHorizontalDragEnd: _busy
            ? null
            : (_) => setState(() {
                _dragging = false;
                _offset = _offset.abs() >= _actionWidth / 3
                    ? _offset.sign * _actionWidth
                    : 0;
              }),
        onHorizontalDragCancel: () => setState(() {
          _dragging = false;
          _offset = 0;
        }),
        child: ClipRect(
          child: Stack(
            children: [
              if (_offset != 0)
                Positioned(
                  top: 0,
                  bottom: 0,
                  left: _offset > 0 ? 0 : null,
                  right: _offset < 0 ? 0 : null,
                  child: _action(
                    delete: _offset < 0,
                    background: _offset < 0
                        ? colors.errorContainer
                        : colors.secondaryContainer,
                    foreground: _offset < 0
                        ? colors.onErrorContainer
                        : colors.onSecondaryContainer,
                  ),
                ),
              AnimatedContainer(
                duration: _dragging
                    ? Duration.zero
                    : const Duration(milliseconds: 160),
                transform: Matrix4.translationValues(_offset, 0, 0),
                child: Semantics(
                  customSemanticsActions: {
                    CustomSemanticsAction(label: _completionLabel): () =>
                        _act(delete: false),
                    const CustomSemanticsAction(label: '删除事项'): () =>
                        _act(delete: true),
                  },
                  child: Material(
                    color: theme.scaffoldBackgroundColor,
                    child: tile,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  String _caption(BuildContext context, AgendaDayPoint point) {
    final time = point.time;
    if (time == null) return point.caption;
    final label = MaterialLocalizations.of(context).formatTimeOfDay(
      TimeOfDay.fromDateTime(time),
      alwaysUse24HourFormat: true,
    );
    return '$label ${point.caption}';
  }

  List<String> _details(BuildContext context) {
    final pending = item.reminders.where((reminder) => reminder.pending);
    final first = pending.firstOrNull?.moment;
    return [
      if (item.schedule?.moment case final schedule?)
        '安排：${formatAgendaMoment(context, schedule)}',
      if (item.due?.moment case final due?)
        '截止：${formatAgendaMoment(context, due)}',
      if (first != null)
        '提醒：${formatAgendaMoment(context, first)}${pending.length > 1 ? ' 等 ${pending.length} 条' : ''}'
      else if (pending.isNotEmpty)
        '${pending.length} 条提醒',
    ];
  }
}
