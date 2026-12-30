import 'dart:convert';

import 'package:timezone/timezone.dart' as tz;

import '../models/course.dart';
import '../models/schedule_table.dart';
import '../models/time_table.dart';
import '../utils/course_start_time.dart';

class CourseReminder {
  const CourseReminder(this.key, this.course, this.start, this.trigger);
  final String key;
  final Course course;
  final tz.TZDateTime start;
  final tz.TZDateTime trigger;

  String get clock =>
      '${start.hour.toString().padLeft(2, '0')}:${start.minute.toString().padLeft(2, '0')}';
}

/// Plan in campus time even when the device is in another time zone.
List<CourseReminder> planCourseReminders({
  required DateTime now,
  required ScheduleTable table,
  required List<Course> courses,
  required List<TimeDetail> details,
  required int minutes,
  required Set<String> alreadyDue,
}) {
  final zone = tz.getLocation('Asia/Shanghai');
  final today = tz.TZDateTime.from(now, zone);
  final firstDay = tz.TZDateTime.parse(zone, table.startDate);
  final currentWeek =
      (today.difference(firstDay).inSeconds / Duration.secondsPerDay / 7)
          .floor() +
      1;
  final reminders = <String, CourseReminder>{};
  for (var week = currentWeek; week <= currentWeek + 1; week++) {
    if (week < 1 || week > table.maxWeek) continue;
    for (final course in courses) {
      if (!course.inWeek(week)) continue;
      final time = resolveCourseStartTime(course, details);
      if (time == null) continue;
      final parts = time.split(':');
      final date = firstDay.add(
        Duration(days: (week - 1) * 7 + course.day - 1),
      );
      final start = tz.TZDateTime(
        zone,
        date.year,
        date.month,
        date.day,
        int.parse(parts.first),
        int.parse(parts.last),
      );
      final trigger = start.subtract(Duration(minutes: minutes));
      if (!trigger.isAfter(now)) continue;
      // Course IDs are regenerated when the same semester is imported again.
      final key = jsonEncode([
        table.id,
        date.millisecondsSinceEpoch,
        course.startNode,
        course.courseName,
        course.teacher,
        course.room,
      ]);
      if (!alreadyDue.contains(key)) {
        reminders[key] = CourseReminder(key, course, start, trigger);
      }
    }
  }
  return reminders.values.toList()
    ..sort((a, b) => a.trigger.compareTo(b.trigger));
}
