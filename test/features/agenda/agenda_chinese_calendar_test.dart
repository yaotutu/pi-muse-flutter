import 'package:flutter_test/flutter_test.dart';
import 'package:pi_muse_flutter/src/features/agenda/agenda_chinese_calendar.dart';

void main() {
  test(
    'the lunar grid prefers festivals and names the first day of a month',
    () {
      final newYear = chineseCalendarDay(DateTime(2026, 2, 17));
      expect(newYear.lunarDate, '正月初一');
      expect(newYear.shortLabel, '春节');
      expect(chineseCalendarDay(DateTime(2026, 2, 16)).festival, '除夕');
      expect(chineseCalendarDay(DateTime(2026, 4, 5)).festival, '清明节');
      final leapMonth = chineseCalendarDay(DateTime(2025, 7, 25));
      expect(leapMonth.lunarDate, '闰六月初一');
      expect(leapMonth.shortLabel, '闰六月');
    },
  );

  test('published holidays include both ends and makeup can cross months', () {
    expect(chineseCalendarDay(DateTime(2025, 6, 2)).holidayName, '端午节');
    expect(chineseCalendarDay(DateTime(2025, 6, 2)).isDayOff, isTrue);
    expect(chineseCalendarDay(DateTime(2025, 6, 3)).isDayOff, isFalse);
    final workday = chineseCalendarDay(DateTime(2027, 1, 31));
    expect(workday.holidayName, '春节');
    expect(workday.isMakeupWorkday, isTrue);
    expect(workday.isDayOff, isFalse);
    expect(chineseCalendarDay(DateTime(2026, 9, 20)).isMakeupWorkday, isTrue);
    expect(chineseCalendarDay(DateTime(2026, 9, 19)).isMakeupWorkday, isFalse);
  });

  test(
    'calendar holidays do not infer work status outside published years',
    () {
      final day = chineseCalendarDay(DateTime(2028, 1, 1));
      expect(day.festival, '元旦');
      expect(day.lunarDate, isNotEmpty);
      expect(day.isDayOff, isFalse);
      expect(day.isMakeupWorkday, isFalse);
      expect(day.holidayName, isNull);
    },
  );
}
