import '../models/course.dart';
import '../models/time_table.dart';
import 'building_time_override.dart';

final _clock = RegExp(r'^([01]?\d|2[0-3]):[0-5]\d$');

/// Resolve the same local wall time for the timetable, widget and reminders.
String? resolveCourseStartTime(Course course, List<TimeDetail> details) =>
    _resolveTime(course, details, start: true);

String? resolveCourseEndTime(Course course, List<TimeDetail> details) =>
    _resolveTime(course, details, start: false);

String? _resolveTime(
  Course course,
  List<TimeDetail> details, {
  required bool start,
}) {
  final custom = (start ? course.startTime : course.endTime)?.trim();
  if (custom != null && _clock.hasMatch(custom)) return custom;
  final node = start ? course.startNode : course.startNode + course.step - 1;
  final override = start
      ? BuildingTimeOverride.getOverrideStartTime(course.room, node)
      : BuildingTimeOverride.getOverrideEndTime(course.room, node);
  if (override != null) return override;
  for (final detail in details) {
    if (detail.node != node) continue;
    final value = (start ? detail.startTime : detail.endTime).trim();
    if (_clock.hasMatch(value)) return value;
  }
  return null;
}

String courseTimeRange(Course course, List<TimeDetail> details) {
  final start = resolveCourseStartTime(course, details);
  final end = resolveCourseEndTime(course, details);
  if (start == null) return '';
  return end == null ? start : '$start - $end';
}
