import 'package:flutter_test/flutter_test.dart';
import 'package:mysues/models/course.dart';
import 'package:mysues/models/schedule_table.dart';
import 'package:mysues/services/course_reminder_planner.dart';
import 'package:timezone/data/latest_all.dart' as tz;

void main() {
  setUpAll(tz.initializeTimeZones);
  final table = ScheduleTable(
    id: 1,
    tableName: 'Fall',
    startDate: '2026-09-07',
  );
  late Course course;
  setUp(() {
    course = Course(
      courseName: 'Math',
      day: 1,
      room: 'D101',
      startNode: 3,
      startWeek: 1,
      endWeek: 1,
      color: '',
    );
  });
  List<CourseReminder> plan({
    int minutes = 30,
    int minute = 0,
    Set<String> due = const {},
  }) => planCourseReminders(
    now: DateTime.utc(2026, 9, 7, 1, minute),
    table: table,
    courses: [course],
    details: [],
    minutes: minutes,
    alreadyDue: due,
  );

  test('Shanghai time and explicit override without time details', () {
    expect(plan().single.trigger.toUtc(), DateTime.utc(2026, 9, 7, 1, 45));
    course.startTime = '10:20';
    expect(plan().single.trigger.toUtc(), DateTime.utc(2026, 9, 7, 1, 50));
  });
  test('skip expired or exact triggers and prevent repeats after reimport', () {
    final key = plan().single.key;
    expect(plan(minute: 45), isEmpty);
    expect(plan(minute: 50), isEmpty);
    course.id = 900;
    expect(plan(minute: 50, minutes: 15, due: {key}), isEmpty);
    course.teacher = 'Other';
    expect(plan(minute: 50, minutes: 15, due: {key}), hasLength(1));
  });
  test(
    'schedule only this and next week, respecting parity and semester end',
    () {
      course.endWeek = 16;
      expect(plan(), hasLength(2));
      course.type = 2;
      expect(plan().single.start.day, 14);
      course.type = 1;
      expect(plan().single.start.day, 7);
    },
  );
}
