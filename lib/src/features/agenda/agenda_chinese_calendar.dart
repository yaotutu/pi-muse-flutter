import 'package:lunar/lunar.dart' show Solar;

/// 日期本身的说明。节日名称和年度放假状态分别计算。
class ChineseCalendarDay {
  const ChineseCalendarDay({
    required this.lunarDate,
    required this.shortLabel,
    this.festival,
    this.holidayName,
    this.isDayOff = false,
    this.isMakeupWorkday = false,
  });

  final String lunarDate;
  final String shortLabel;
  final String? festival;
  final String? holidayName;
  final bool isDayOff;
  final bool isMakeupWorkday;
}

typedef _Holiday = (String name, int start, int end, List<int> makeup);

// 月日用 MMDD 表示，放假范围首尾都包含。只填写国务院办公厅已公布的安排。
const _holidays = <int, List<_Holiday>>{
  // 国办发明电〔2024〕12号：https://app.www.gov.cn/govdata/gov/202411/12/521605/article.html
  2025: [
    ('元旦', 101, 101, []),
    ('春节', 128, 204, [126, 208]),
    ('清明节', 404, 406, []),
    ('劳动节', 501, 505, [427]),
    ('端午节', 531, 602, []),
    ('国庆节、中秋节', 1001, 1008, [928, 1011]),
  ],
  // 国办发明电〔2025〕7号：https://www.beijing.gov.cn/zhengce/zhengcefagui/202511/t20251104_4258873.html
  2026: [
    ('元旦', 101, 103, [104]),
    ('春节', 215, 223, [214, 228]),
    ('清明节', 404, 406, []),
    ('劳动节', 501, 505, [509]),
    ('端午节', 619, 621, []),
    ('中秋节', 925, 927, []),
    ('国庆节', 1001, 1007, [920, 1010]),
  ],
  // 国办发明电〔2026〕10号：https://www.xinhuanet.com/politics/20261105/f90cd6ad4df94ab4833b141e52ccfc13/c.html
  2027: [
    ('元旦', 101, 103, []),
    ('春节', 205, 213, [131, 214]),
    ('清明节', 403, 405, []),
    ('劳动节', 501, 505, [508]),
    ('端午节', 609, 609, []),
    ('中秋节', 915, 915, []),
    ('国庆节', 1001, 1007, [926, 1009]),
  ],
};

const _solarFestivals = {101: '元旦', 501: '劳动节', 1001: '国庆节'};
const _lunarFestivals = {
  101: '春节',
  115: '元宵节',
  505: '端午节',
  707: '七夕',
  815: '中秋节',
  909: '重阳节',
  1208: '腊八节',
};

// 复用最近两个日历范围的转换结果，避免选中日期或筛选时重复计算。
final _recentDays = <int, ChineseCalendarDay>{};

ChineseCalendarDay chineseCalendarDay(DateTime day) {
  final monthDay = day.month * 100 + day.day;
  final key = day.year * 10000 + monthDay;
  if (_recentDays[key] case final cached?) return cached;
  if (_recentDays.length >= 96) _recentDays.clear();
  return _recentDays[key] = _describe(day, monthDay);
}

ChineseCalendarDay _describe(DateTime day, int monthDay) {
  var festival = _solarFestivals[monthDay];
  var lunarDate = '';
  var lunarLabel = '';
  if (day.year >= 1900 && day.year <= 2100) {
    final lunar = Solar.fromYmd(day.year, day.month, day.day).getLunar();
    final month = '${lunar.getMonthInChinese()}月';
    final lunarDay = lunar.getDayInChinese();
    lunarDate = '$month$lunarDay';
    lunarLabel = lunar.getDay() == 1 ? month : lunarDay;
    festival ??= _lunarFestivals[lunar.getMonth() * 100 + lunar.getDay()];
    if (festival == null && lunar.getJieQi() == '清明') festival = '清明节';
    if (festival == null && lunar.getFestivals().contains('除夕')) {
      festival = '除夕';
    }
  }
  String? holidayName;
  var isDayOff = false;
  var isMakeupWorkday = false;
  for (final (name, start, end, makeup)
      in _holidays[day.year] ?? const <_Holiday>[]) {
    isDayOff = monthDay >= start && monthDay <= end;
    isMakeupWorkday = makeup.contains(monthDay);
    if (isDayOff || isMakeupWorkday) {
      holidayName = name;
      break;
    }
  }
  return ChineseCalendarDay(
    lunarDate: lunarDate,
    shortLabel: festival ?? lunarLabel,
    festival: festival,
    holidayName: holidayName,
    isDayOff: isDayOff,
    isMakeupWorkday: isMakeupWorkday,
  );
}
