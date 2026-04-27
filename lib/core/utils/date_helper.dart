import 'package:intl/intl.dart';
import '../constants/app_strings.dart';

class DateHelper {
  /// يُحوّل weekday من Dart (1=إثنين..6=سبت..7=أحد)
  /// إلى index في أسبوعنا الذي يبدأ من السبت
  /// 0=سبت، 1=أحد، 2=إثنين، 3=ثلاثاء، 4=أربعاء، 5=خميس، 6=جمعة
  static int weekDayIndex(DateTime date) {
    return switch (date.weekday) {
      6 => 0, // السبت
      7 => 1, // الأحد
      1 => 2, // الاثنين
      2 => 3, // الثلاثاء
      3 => 4, // الأربعاء
      4 => 5, // الخميس
      5 => 6, // الجمعة
      _ => 0,
    };
  }

  /// يُرجع تاريخ السبت الأخير (بداية الأسبوع الحالي)
  static DateTime getWeekStart(DateTime date) {
    final daysFromSat = weekDayIndex(date);
    final sat = date.subtract(Duration(days: daysFromSat));
    return DateTime(sat.year, sat.month, sat.day);
  }

  /// يُرجع قائمة بأيام الأسبوع الحالي من السبت إلى الجمعة
  static List<DateTime> getWeekDays(DateTime date) {
    final saturday = getWeekStart(date);
    return List.generate(7, (i) => saturday.add(Duration(days: i)));
  }

  static String formatDate(DateTime date) {
    final day = AppStrings.days[weekDayIndex(date)];
    final month = AppStrings.months[date.month - 1];
    return '$day، ${date.day} $month ${date.year}';
  }

  static String formatTime(DateTime time) {
    return DateFormat('hh:mm a', 'ar').format(time);
  }

  static String formatDuration(Duration duration) {
    final h = duration.inHours;
    final m = duration.inMinutes.remainder(60);
    if (h == 0) return '${m}د';
    return '${h}س ${m}د';
  }

  static String formatHours(double hours) {
    final h = hours.floor();
    final m = ((hours - h) * 60).round();
    return '${h}:${m.toString().padLeft(2, '0')}';
  }

  static bool isSameDay(DateTime a, DateTime b) =>
      a.year == b.year && a.month == b.month && a.day == b.day;
}