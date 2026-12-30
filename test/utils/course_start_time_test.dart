import 'package:flutter_test/flutter_test.dart';
import 'package:mysues/models/course.dart';
import 'package:mysues/models/time_table.dart';
import 'package:mysues/utils/course_start_time.dart';

void main() {
  test('explicit start, building override, timetable and missing data', () {
    final course = Course(
      courseName: 'Math',
      day: 1,
      room: 'D101',
      startNode: 3,
      startWeek: 1,
      endWeek: 16,
      color: '',
      startTime: '10:20',
    );
    expect(resolveCourseStartTime(course, []), '10:20');
    course.startTime = '25:01';
    expect(resolveCourseStartTime(course, []), '10:15');
    course.startNode = 1;
    expect(resolveCourseStartTime(course, []), isNull);
    final detail = TimeDetail(
      node: 1,
      startTime: '8:00',
      endTime: '8:40',
      timeTableId: 1,
    );
    expect(resolveCourseStartTime(course, [detail]), '8:00');
    detail.startTime = '8:60';
    expect(resolveCourseStartTime(course, [detail]), isNull);
  });
}
