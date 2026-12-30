import 'dart:async';
import 'dart:convert';

import 'package:flutter/services.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mysues/models/course.dart';
import 'package:mysues/models/schedule_table.dart';
import 'package:mysues/services/notification_service.dart';
import 'package:mysues/services/schedule_service.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:timezone/timezone.dart' as tz;

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  AndroidFlutterLocalNotificationsPlugin.registerWith();
  final service = NotificationService();
  const channel = MethodChannel('dexterous.com/flutter/local_notifications');
  final messenger =
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
  final calls = <MethodCall>[];
  setUp(() async {
    calls.clear();
    messenger.setMockMethodCallHandler(channel, (call) async {
      calls.add(call);
      return switch (call.method) {
        'initialize' || 'requestNotificationsPermission' => true,
        'requestExactAlarmsPermission' => false,
        _ => null,
      };
    });
    await service.init();
    SharedPreferences.setMockInitialValues({});
  });
  tearDown(() => messenger.setMockMethodCallHandler(channel, null));

  test(
    'default, bounds, disabled persistence, and invalid stored type',
    () async {
      expect(await service.getCourseReminderMinutes(), 15);
      for (final value in [0, 121]) {
        expect(() => service.setCourseReminderMinutes(value), throwsRangeError);
      }
      for (final value in [1, 120]) {
        await service.setCourseReminderMinutes(value);
        expect(await service.getCourseReminderMinutes(), value);
      }
      SharedPreferences.setMockInitialValues({
        'notification_course_reminder_minutes': 'bad',
      });
      expect(await service.getCourseReminderMinutes(), 15);
      expect(calls.where((c) => c.method == 'zonedSchedule'), isEmpty);
    },
  );

  test(
    'denied Android exact alarm permission blocks course enablement',
    () async {
      expect(await service.requestPermissions(requireExact: true), isFalse);
    },
  );

  test('timetable writes refresh pending course IDs only', () async {
    SharedPreferences.setMockInitialValues({
      'notification_course_reminder': true,
      '_scheduled_course_ids': <String>['1000'],
      '_scheduled_exam_ids': <String>['5000'],
    });
    final cancelled = Completer<void>();
    messenger.setMockMethodCallHandler(channel, (call) async {
      calls.add(call);
      if (call.method == 'cancel') cancelled.complete();
      return null;
    });
    ScheduleDataService.onScheduleChanged = service.onScheduleChanged;
    addTearDown(() => ScheduleDataService.onScheduleChanged = null);
    await ScheduleDataService.saveTimeDetails([]);
    await ScheduleDataService.saveTimeDetails([]);
    expect(calls.where((c) => c.method == 'cancel'), isEmpty);
    await cancelled.future.timeout(const Duration(seconds: 3));
    await Future<void>.delayed(Duration.zero);
    final cancellations = calls.where((c) => c.method == 'cancel');
    expect(cancellations.single.arguments['id'], 1000);
    final prefs = await SharedPreferences.getInstance();
    expect(prefs.getStringList('_scheduled_course_ids'), isEmpty);
    expect(prefs.getStringList('_scheduled_exam_ids'), ['5000']);
  });

  test(
    'rapid changes replace course requests, leaving exam requests alone',
    () async {
      final now = tz.TZDateTime.now(tz.local);
      final monday = now.subtract(Duration(days: now.weekday - 1));
      final table = ScheduleTable(
        id: 1,
        tableName: 'A',
        startDate: monday.toIso8601String().split('T').first,
      );
      final course = Course(
        tableId: 1,
        courseName: 'Math',
        day: 1,
        room: 'D101',
        startNode: 3,
        startWeek: 2,
        endWeek: 2,
        color: '',
      );
      SharedPreferences.setMockInitialValues({
        'current_table_id': 1,
        'schedule_tables': jsonEncode([table.toJson()]),
        'schedule_courses': jsonEncode([course.toJson()]),
        '_scheduled_exam_ids': <String>['5000'],
      });
      final prefs = await SharedPreferences.getInstance();
      await service.setCourseReminderEnabled(true);
      await Future.wait([
        service.setCourseReminderMinutes(17),
        service.setCourseReminderMinutes(30),
      ]);
      final requests = calls.where((c) => c.method == 'zonedSchedule').toList();
      expect(requests, hasLength(3));
      expect(requests.last.arguments['scheduledDateTime'], contains('09:45'));
      expect(requests.last.arguments['body'], contains('10:15'));
      expect(requests.last.arguments['timeZoneName'], 'Asia/Shanghai');
      await service.setCourseReminderEnabled(false);
      expect(await service.getCourseReminderMinutes(), 30);
      expect(prefs.getStringList('_scheduled_course_ids'), isEmpty);
      expect(prefs.getStringList('_scheduled_exam_ids'), ['5000']);
      final cancels = calls.where((c) => c.method == 'cancel');
      expect(cancels.map((c) => c.arguments['id']), [1000, 1000, 1000]);
      await service.setCourseReminderEnabled(true);
      await prefs.setInt('current_table_id', 0);
      await service.scheduleCourseReminders();
      expect(prefs.getStringList('_scheduled_course_ids'), isEmpty);
    },
  );
}
