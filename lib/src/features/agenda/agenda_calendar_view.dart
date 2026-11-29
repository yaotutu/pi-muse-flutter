import 'package:material_ui/material_ui.dart';

import 'agenda_calendar.dart';
import 'agenda_chinese_calendar.dart';
import 'agenda_models.dart';

const _weekdays = ['一', '二', '三', '四', '五', '六', '日'];

String agendaDateLabel(DateTime day) => '${day.month}月${day.day}日';

String _fullDate(DateTime day) => '${day.year}年${agendaDateLabel(day)}';

String agendaWeekday(DateTime day) => '周${_weekdays[day.weekday - 1]}';

IconData agendaDayIcon(AgendaDayKind kind) => switch (kind) {
  AgendaDayKind.schedule => Icons.event,
  AgendaDayKind.due => Icons.flag_outlined,
  AgendaDayKind.reminder => Icons.alarm,
};

Color agendaDayColor(AgendaDayKind kind, ColorScheme colors) => switch (kind) {
  AgendaDayKind.schedule => colors.primary,
  AgendaDayKind.due => colors.error,
  AgendaDayKind.reminder => colors.tertiary,
};

/// 日期导航、周条和月历共用同一套日期单元。
class AgendaCalendarView extends StatelessWidget {
  const AgendaCalendarView({
    super.key,
    required this.view,
    required this.selectedDay,
    required this.today,
    required this.range,
    required this.days,
    required this.onDay,
  });

  final AgendaView view;
  final DateTime selectedDay;
  final DateTime today;
  final AgendaDateRange range;
  final Map<DateTime, List<AgendaDayItem>> days;
  final ValueChanged<DateTime> onDay;

  String get _title {
    final last = shiftAgendaDay(range.end, -1);
    final end = last.year == range.start.year
        ? agendaDateLabel(last)
        : _fullDate(last);
    return switch (view) {
      AgendaView.day => _fullDate(selectedDay),
      AgendaView.week => '${_fullDate(range.start)} – $end',
      AgendaView.month => '${selectedDay.year}年${selectedDay.month}月',
    };
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final scaler = MediaQuery.textScalerOf(context);
    final dateStyle = theme.textTheme.labelLarge!.copyWith(height: 1.1);
    final lunarStyle = theme.textTheme.labelSmall!.copyWith(height: 1.1);
    final preferredRowHeight =
        ((scaler.scale(dateStyle.fontSize!) +
                        scaler.scale(lunarStyle.fontSize!)) *
                    1.1 +
                16)
            .clamp(48.0, double.infinity);
    final calendarDays = agendaDays(range).toList(growable: false);
    final selectedInfo = chineseCalendarDay(selectedDay);
    final status = _holidayStatus(selectedInfo);
    final subtitle = [
      '${agendaDateLabel(selectedDay)} ${agendaWeekday(selectedDay)}',
      if (selectedInfo.lunarDate.isNotEmpty) '农历${selectedInfo.lunarDate}',
      ?selectedInfo.festival,
      ?status,
    ].join(' · ');

    return Card.filled(
      key: const Key('agenda-calendar'),
      margin: const EdgeInsets.fromLTRB(8, 8, 8, 4),
      color: colors.surfaceContainerLow,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(4, 0, 4, 6),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                IconButton(
                  tooltip: '上${view.period}',
                  icon: const Icon(Icons.chevron_left),
                  onPressed: () => onDay(view.move(selectedDay, -1)),
                ),
                Expanded(
                  child: Semantics(
                    header: true,
                    child: Text(
                      _title,
                      textAlign: TextAlign.center,
                      style: theme.textTheme.titleMedium,
                    ),
                  ),
                ),
                IconButton(
                  tooltip: '下${view.period}',
                  icon: const Icon(Icons.chevron_right),
                  onPressed: () => onDay(view.move(selectedDay, 1)),
                ),
              ],
            ),
            Row(
              children: [
                for (final label in _weekdays)
                  Expanded(
                    child: Text(
                      label,
                      textAlign: TextAlign.center,
                      style: theme.textTheme.labelSmall?.copyWith(
                        color: colors.onSurfaceVariant,
                      ),
                    ),
                  ),
              ],
            ),
            Flexible(
              child: LayoutBuilder(
                builder: (context, constraints) {
                  const columns = DateTime.daysPerWeek;
                  final rows = calendarDays.length ~/ columns;
                  final rowHeight = preferredRowHeight.clamp(
                    0.0,
                    constraints.maxHeight / rows,
                  );
                  return Column(
                    key: ValueKey('agenda-grid-${view.name}'),
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      for (var row = 0; row < rows; row++)
                        SizedBox(
                          height: rowHeight,
                          child: Row(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              for (final day
                                  in calendarDays
                                      .skip(row * columns)
                                      .take(columns))
                                Expanded(
                                  child: _DayCell(
                                    day: day,
                                    today: day == today,
                                    selected: day == selectedDay,
                                    spill:
                                        view == AgendaView.month &&
                                        day.month != selectedDay.month,
                                    dateStyle: dateStyle,
                                    lunarStyle: lunarStyle,
                                    marks: {
                                      for (final item
                                          in days[day] ??
                                              const <AgendaDayItem>[])
                                        for (final point in item.points)
                                          point.kind,
                                    },
                                    onTap: () => onDay(day),
                                  ),
                                ),
                            ],
                          ),
                        ),
                    ],
                  );
                },
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(8, 6, 8, 0),
              child: Text(
                subtitle,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                textAlign: TextAlign.center,
                style: theme.textTheme.labelMedium?.copyWith(
                  color: colors.onSurfaceVariant,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

String? _holidayStatus(ChineseCalendarDay info) {
  final name = info.holidayName;
  if (info.isDayOff) return name == null ? '放假' : '$name放假';
  if (info.isMakeupWorkday) return name == null ? '调休上班' : '$name调休上班';
  return null;
}

class _DayCell extends StatelessWidget {
  const _DayCell({
    required this.day,
    required this.today,
    required this.selected,
    required this.spill,
    required this.dateStyle,
    required this.lunarStyle,
    required this.marks,
    required this.onTap,
  });

  final DateTime day;
  final bool today;
  final bool selected;
  final bool spill;
  final TextStyle dateStyle;
  final TextStyle lunarStyle;
  final Set<AgendaDayKind> marks;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final info = chineseCalendarDay(day);
    final status = _holidayStatus(info);
    final badge = info.isDayOff
        ? '休'
        : info.isMakeupWorkday
        ? '班'
        : null;
    final shape = RoundedRectangleBorder(
      borderRadius: BorderRadius.circular(16),
      side: today && !selected
          ? BorderSide(color: colors.primary)
          : BorderSide.none,
    );
    final numberColor = selected
        ? colors.onPrimaryContainer
        : !spill && day.weekday >= DateTime.saturday
        ? colors.secondary
        : spill
        ? colors.onSurfaceVariant
        : colors.onSurface;
    final subColor = selected
        ? colors.onPrimaryContainer
        : colors.onSurfaceVariant;
    return Semantics(
      key: ValueKey('agenda-day-${formatAgendaDate(day)}'),
      label: [
        _fullDate(day),
        agendaWeekday(day),
        if (today) '今天',
        if (info.lunarDate.isNotEmpty) '农历${info.lunarDate}',
        ?info.festival,
        ?status,
        for (final kind in marks) kind.label,
      ].join('，'),
      selected: selected,
      button: true,
      onTap: onTap,
      excludeSemantics: true,
      child: Padding(
        padding: const EdgeInsets.all(1),
        child: Material(
          color: selected ? colors.primaryContainer : Colors.transparent,
          shape: shape,
          clipBehavior: Clip.antiAlias,
          child: InkWell(
            customBorder: shape,
            onTap: onTap,
            child: FittedBox(
              fit: BoxFit.scaleDown,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    '${day.day}',
                    style: dateStyle.copyWith(
                      color: numberColor,
                      fontWeight: selected || today
                          ? FontWeight.w700
                          : FontWeight.w500,
                    ),
                  ),
                  Text(
                    info.shortLabel,
                    style: lunarStyle.copyWith(color: subColor),
                  ),
                  SizedBox(
                    height: 12,
                    child: FittedBox(
                      fit: BoxFit.scaleDown,
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          if (badge != null)
                            Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 3,
                              ),
                              decoration: BoxDecoration(
                                color: info.isDayOff
                                    ? colors.tertiaryContainer
                                    : colors.secondaryContainer,
                                borderRadius: BorderRadius.circular(4),
                              ),
                              child: Text(
                                badge,
                                style: lunarStyle.copyWith(
                                  color: info.isDayOff
                                      ? colors.onTertiaryContainer
                                      : colors.onSecondaryContainer,
                                ),
                              ),
                            ),
                          for (final kind in AgendaDayKind.values)
                            if (marks.contains(kind))
                              Icon(
                                agendaDayIcon(kind),
                                size: 10,
                                color: agendaDayColor(kind, colors),
                              ),
                        ],
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
