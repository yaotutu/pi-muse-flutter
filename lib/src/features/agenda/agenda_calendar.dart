import 'agenda_models.dart';

/// 三个视图共用一个自然日。日视图也显示该日所在的周。
enum AgendaView {
  day('日', '一天'),
  week('周', '一周'),
  month('月', '个月');

  const AgendaView(this.label, this.period);
  final String label;
  final String period;

  AgendaDateRange rangeFor(DateTime day) {
    final first = this == month ? DateTime(day.year, day.month) : day;
    final start = shiftAgendaDay(first, DateTime.monday - first.weekday);
    if (this != month) return (start: start, end: shiftAgendaDay(start, 7));
    final last = DateTime(day.year, day.month + 1, 0);
    return (start: start, end: shiftAgendaDay(last, 8 - last.weekday));
  }

  DateTime move(DateTime day, int direction) => switch (this) {
    AgendaView.day => shiftAgendaDay(day, direction),
    AgendaView.week => shiftAgendaDay(day, direction * 7),
    AgendaView.month => DateTime(
      day.year,
      day.month + direction,
      day.day.clamp(1, DateTime(day.year, day.month + direction + 1, 0).day),
    ),
  };
}

typedef AgendaDateRange = ({DateTime start, DateTime end});

DateTime agendaDay(DateTime time) => DateTime(time.year, time.month, time.day);

DateTime shiftAgendaDay(DateTime date, int days) =>
    DateTime(date.year, date.month, date.day + days);

Iterable<DateTime> agendaDays(AgendaDateRange range) sync* {
  for (
    var day = range.start;
    day.isBefore(range.end);
    day = shiftAgendaDay(day, 1)
  ) {
    yield day;
  }
}

bool _inRange(DateTime day, AgendaDateRange range) =>
    !day.isBefore(range.start) && day.isBefore(range.end);

/// 安排、截止、提醒分别定位到自然日。用实例时区解释具体时刻。
enum AgendaDayKind {
  schedule('安排'),
  due('截止'),
  reminder('提醒');

  const AgendaDayKind(this.label);
  final String label;
}

class AgendaDayPoint {
  const AgendaDayPoint(this.kind, this.time, {this.label});

  final AgendaDayKind kind;
  final DateTime? time;
  final String? label;

  String get caption => label ?? kind.label;
}

class AgendaDayItem {
  AgendaDayItem(this.item, this.points);

  final AgendaItem item;
  final List<AgendaDayPoint> points;
}

/// 只投影可见范围，长时间跨度的安排不会为每个历史日分配条目。
Map<DateTime, List<AgendaDayItem>> agendaDayItems(
  Iterable<AgendaItem> items,
  AgendaDateRange range,
  String? instanceZone,
) {
  final result = <DateTime, List<AgendaDayItem>>{};
  for (final item in items) {
    final points = <DateTime, List<AgendaDayPoint>>{};
    void add(DateTime day, AgendaDayPoint point) {
      if (_inRange(day, range)) (points[day] ??= []).add(point);
    }

    DateTime timeOf(AgendaMoment moment) {
      final instant = moment.instant;
      final zoned = instant == null
          ? null
          : agendaTimeInZone(instant, instanceZone);
      return zoned ?? moment.wallClock;
    }

    if (item.schedule?.moment case final start?) {
      final startTime = timeOf(start);
      final first = agendaDay(startTime);
      final end = item.scheduleEnd;
      final endTime = end == null ? null : timeOf(end);
      final last = endTime == null ? first : agendaDay(endTime);
      final from = first.isBefore(range.start) ? range.start : first;
      for (
        var day = from;
        !day.isAfter(last) && day.isBefore(range.end);
        day = shiftAgendaDay(day, 1)
      ) {
        final begins = day == first;
        final ends = day == last && !begins && end?.hasTime == true;
        add(
          day,
          AgendaDayPoint(
            AgendaDayKind.schedule,
            begins && start.hasTime
                ? startTime
                : ends
                ? endTime
                : null,
            label: begins || start.dateOnly
                ? null
                : ends
                ? '安排结束'
                : '持续安排',
          ),
        );
      }
    }
    if (item.due?.moment case final due?) {
      final time = timeOf(due);
      add(
        agendaDay(time),
        AgendaDayPoint(AgendaDayKind.due, due.hasTime ? time : null),
      );
    }
    for (final reminder in item.reminders) {
      if (reminder.reminderStatus == AgendaReminderStatus.cancelled) continue;
      final moment = reminder.moment;
      if (moment == null) continue;
      final time = timeOf(moment);
      add(
        agendaDay(time),
        AgendaDayPoint(
          AgendaDayKind.reminder,
          moment.hasTime ? time : null,
          label: reminder.pending ? null : '已提醒',
        ),
      );
    }
    for (final entry in points.entries) {
      entry.value.sort(compareAgendaDayPoints);
      (result[entry.key] ??= []).add(AgendaDayItem(item, entry.value));
    }
  }
  for (final entries in result.values) {
    entries.sort(
      (a, b) => compareAgendaDayPoints(a.points.first, b.points.first),
    );
  }
  return result;
}

int compareAgendaDayPoints(AgendaDayPoint a, AgendaDayPoint b) {
  final first = a.time;
  final second = b.time;
  // 比较显示的时分秒。UTC 仅作为墙上时间容器，避免 DST 影响排序。
  int seconds(DateTime time) =>
      time.hour * 3600 + time.minute * 60 + time.second;
  final order = (first == null ? -1 : seconds(first)).compareTo(
    second == null ? -1 : seconds(second),
  );
  return order != 0 ? order : a.kind.index.compareTo(b.kind.index);
}

bool isUndatedAgendaItem(AgendaItem item) =>
    item.schedule == null &&
    item.due == null &&
    !item.reminders.any(
      (reminder) =>
          reminder.reminderStatus != AgendaReminderStatus.cancelled &&
          reminder.moment != null,
    );
