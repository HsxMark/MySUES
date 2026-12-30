import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:timezone/timezone.dart' as tz;
import 'package:timezone/data/latest_all.dart' as tz_data;
import 'course_reminder_planner.dart';
import '../services/schedule_service.dart';
import '../services/exam_service.dart';
import '../l10n/app_localizations.dart';
import '../utils/exam_status.dart';
import 'locale_service.dart';

class NotificationService {
  static final NotificationService _instance = NotificationService._();
  factory NotificationService() => _instance;
  NotificationService._();

  final FlutterLocalNotificationsPlugin _plugin =
      FlutterLocalNotificationsPlugin();

  static const String _courseReminderKey = 'notification_course_reminder';
  static const String _examReminderKey = 'notification_exam_reminder';
  static const String _examReminderDaysKey = 'notification_exam_reminder_days';
  static const String _examReminderHourKey = 'notification_exam_reminder_hour';
  static const String _examReminderMinuteKey =
      'notification_exam_reminder_minute';

  // Notification ID ranges
  static const int _courseIdBase = 1000;
  static const int _courseIdMax = 4999;
  static const int _examIdBase = 5000;
  static const int _examIdMax = 9999;

  // Track scheduled notification IDs for efficient cancellation
  static const String _scheduledCourseIdsKey = '_scheduled_course_ids';
  static const String _scheduledExamIdsKey = '_scheduled_exam_ids';

  Future<void> init() async {
    tz_data.initializeTimeZones();
    tz.setLocalLocation(tz.getLocation('Asia/Shanghai'));

    const androidSettings = AndroidInitializationSettings(
      '@mipmap/ic_launcher',
    );
    const darwinSettings = DarwinInitializationSettings(
      requestAlertPermission: false,
      requestBadgePermission: false,
      requestSoundPermission: false,
    );
    const settings = InitializationSettings(
      android: androidSettings,
      iOS: darwinSettings,
      macOS: darwinSettings,
    );
    await _plugin.initialize(settings);
  }

  Future<bool> requestPermissions({bool requireExact = false}) async {
    final android = _plugin
        .resolvePlatformSpecificImplementation<
          AndroidFlutterLocalNotificationsPlugin
        >();
    if (android != null) {
      final granted = await android.requestNotificationsPermission();
      final exact = await android.requestExactAlarmsPermission();
      return granted == true && (!requireExact || exact == true);
    }

    final ios = _plugin
        .resolvePlatformSpecificImplementation<
          IOSFlutterLocalNotificationsPlugin
        >();
    if (ios != null) {
      final granted = await ios.requestPermissions(
        alert: true,
        badge: true,
        sound: true,
      );
      return granted ?? false;
    }

    final macos = _plugin
        .resolvePlatformSpecificImplementation<
          MacOSFlutterLocalNotificationsPlugin
        >();
    if (macos != null) {
      final granted = await macos.requestPermissions(
        alert: true,
        badge: true,
        sound: true,
      );
      return granted ?? false;
    }

    return false;
  }

  // --- Preference Management ---

  Future<bool> getCourseReminderEnabled() async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getBool(_courseReminderKey) ?? false;
  }

  Future<bool> getExamReminderEnabled() async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getBool(_examReminderKey) ?? false;
  }

  static const _minutesKey = 'notification_course_reminder_minutes';
  static const _courseHistoryKey = '_course_reminder_times';
  static const defaultMinutes = 15;
  static bool validMinutes(int value) => value >= 1 && value <= 120;

  Future<int> getCourseReminderMinutes() async {
    final prefs = await SharedPreferences.getInstance();
    final value = prefs.get(_minutesKey);
    return value is int && validMinutes(value) ? value : defaultMinutes;
  }

  Future<void> setCourseReminderMinutes(int value) {
    if (!validMinutes(value)) throw RangeError.range(value, 1, 120);
    return _enqueueCourseUpdate(() async {
      final prefs = await SharedPreferences.getInstance();
      if (!await prefs.setInt(_minutesKey, value)) {
        await prefs.reload();
        throw StateError('Cannot save reminder minutes');
      }
      if (await getCourseReminderEnabled()) await _refreshCourses();
    });
  }

  Future<void> setCourseReminderEnabled(bool enabled) =>
      _enqueueCourseUpdate(() async {
        final prefs = await SharedPreferences.getInstance();
        if (!await prefs.setBool(_courseReminderKey, enabled)) {
          await prefs.reload();
          throw StateError('Cannot save reminder preference');
        }
        await _refreshCourses();
      });

  Future<void> setExamReminderEnabled(bool enabled) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(_examReminderKey, enabled);
    if (enabled) {
      await scheduleExamReminders();
    } else {
      await cancelExamReminders();
    }
  }

  /// Get exam reminder days before (default: 1)
  Future<int> getExamReminderDays() async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getInt(_examReminderDaysKey) ?? 1;
  }

  /// Get exam reminder time of day (default: 09:00)
  Future<TimeOfDay> getExamReminderTime() async {
    final prefs = await SharedPreferences.getInstance();
    final hour = prefs.getInt(_examReminderHourKey) ?? 9;
    final minute = prefs.getInt(_examReminderMinuteKey) ?? 0;
    return TimeOfDay(hour: hour, minute: minute);
  }

  /// Set exam reminder days before and reschedule
  Future<void> setExamReminderDays(int days) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setInt(_examReminderDaysKey, days);
    if (await getExamReminderEnabled()) {
      await scheduleExamReminders();
    }
  }

  /// Set exam reminder time of day and reschedule
  Future<void> setExamReminderTime(TimeOfDay time) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setInt(_examReminderHourKey, time.hour);
    await prefs.setInt(_examReminderMinuteKey, time.minute);
    if (await getExamReminderEnabled()) {
      await scheduleExamReminders();
    }
  }

  /// Reschedule all enabled notifications (call on app startup)
  Future<void> rescheduleAll() async {
    try {
      if (await getCourseReminderEnabled()) {
        await scheduleCourseReminders();
      }
    } catch (e) {
      debugPrint('Course refresh failed: $e');
    }
    try {
      if (await getExamReminderEnabled()) {
        await scheduleExamReminders();
      }
    } catch (e) {
      debugPrint('NotificationService.rescheduleAll error: $e');
    }
  }

  // --- Course Reminders ---

  // Keep the cancellation / replacement sequence atomic across UI and data changes.
  Future<void> _courseQueue = Future.value();

  Future<void> _enqueueCourseUpdate(Future<void> Function() update) {
    final result = _courseQueue.then((_) => update());
    _courseQueue = result.catchError((Object error) {
      debugPrint('Course reminder update failed: $error');
    });
    return result;
  }

  Timer? _refreshTimer;
  void onScheduleChanged() {
    _refreshTimer?.cancel();
    _refreshTimer = Timer(const Duration(milliseconds: 300), () {
      unawaited(scheduleCourseReminders());
    });
  }

  Future<void> scheduleCourseReminders() => _enqueueCourseUpdate(() async {
    if (await getCourseReminderEnabled()) await _refreshCourses();
  });

  Future<void> cancelCourseReminders() {
    _refreshTimer?.cancel();
    return _enqueueCourseUpdate(() => _refreshCourses(cancelOnly: true));
  }

  Future<void> _refreshCourses({bool cancelOnly = false}) async {
    final prefs = await SharedPreferences.getInstance();
    final now = DateTime.now();
    final history = <String, List<int>>{};
    // Retain elapsed triggers until class starts, even across another refresh.
    // A trigger time is a scheduling record, not a delivery receipt.
    for (final encoded
        in prefs.getStringList(_courseHistoryKey) ?? <String>[]) {
      try {
        if (jsonDecode(encoded) case [String key, int trigger, int start]) {
          if (trigger <= now.millisecondsSinceEpoch &&
              now.millisecondsSinceEpoch < start) {
            history[key] = [trigger, start];
          }
        }
      } on FormatException {
        // Discard a corrupt entry without blocking cancellation of other IDs.
      }
    }
    final l10n = await AppLocalizations.delegate.load(
      LocaleService().effectiveLocale,
    );
    var plan = <CourseReminder>[];
    if (!cancelOnly && await getCourseReminderEnabled()) {
      final tableId = await ScheduleDataService.getCurrentTableId();
      final tables = await ScheduleDataService.loadScheduleTables();
      final table = tables.where((t) => t.id == tableId).firstOrNull;
      if (table != null && tableId != 0) {
        plan = planCourseReminders(
          now: now,
          table: table,
          courses: await ScheduleDataService.loadCourses(tableId: tableId),
          details: await ScheduleDataService.loadTimeDetails(
            timeTableId: table.timeTableId,
          ),
          minutes: await getCourseReminderMinutes(),
          alreadyDue: history.keys.toSet(),
        );
      }
    }

    for (final value
        in prefs.getStringList(_scheduledCourseIdsKey) ?? <String>[]) {
      final id = int.tryParse(value);
      if (id != null && id >= _courseIdBase && id <= _courseIdMax) {
        await _plugin.cancel(id);
      }
    }
    final ids = <String>[];
    Object? firstFailure;
    try {
      for (final item in plan) {
        final id = _courseIdBase + ids.length;
        if (id > _courseIdMax) break;
        if (!item.trigger.isAfter(DateTime.now())) continue;
        final room = item.course.room;
        final roomInfo = room.isEmpty ? '' : '\n${l10n.classroomLabel}: $room';
        try {
          await _scheduleNotification(
            id: id,
            channelId: 'course_reminders',
            channelName: l10n.courseReminder,
            channelDescription: l10n.courseReminderDescription,
            title: l10n.courseReminder,
            body: l10n.courseStartsSoon(
              item.course.courseName,
              item.clock,
              roomInfo,
            ),
            scheduledTime: item.trigger,
          );
        } catch (error) {
          firstFailure ??= error;
          continue;
        }
        ids.add(id.toString());
        history[item.key] = [
          item.trigger.millisecondsSinceEpoch,
          item.start.millisecondsSinceEpoch,
        ];
      }
      if (firstFailure != null) throw firstFailure;
    } finally {
      await prefs.setStringList(_scheduledCourseIdsKey, ids);
      await prefs.setStringList(_courseHistoryKey, [
        for (final entry in history.entries)
          jsonEncode([entry.key, ...entry.value]),
      ]);
    }
  }

  // --- Exam Reminders ---

  Future<void> scheduleExamReminders() async {
    await cancelExamReminders();
    final l10n = await AppLocalizations.delegate.load(
      LocaleService().effectiveLocale,
    );

    final exams = await ExamService.loadExams();
    if (exams.isEmpty) return;

    final daysBefore = await getExamReminderDays();
    final reminderTime = await getExamReminderTime();

    final now = DateTime.now();
    int notificationId = _examIdBase;
    final scheduledIds = <String>[];

    for (final exam in exams) {
      if (isFinishedExamStatus(exam.status)) continue;
      if (notificationId > _examIdMax) break;

      // Parse exam date from timeString
      final examDate = _parseExamDate(exam.timeString);
      if (examDate == null) continue;

      // Notification time: n days before at user-selected time
      final notificationTime = DateTime(
        examDate.year,
        examDate.month,
        examDate.day,
        reminderTime.hour,
        reminderTime.minute,
      ).subtract(Duration(days: daysBefore));

      // Skip if already past
      if (notificationTime.isBefore(now)) continue;

      final currentId = notificationId++;
      final locationInfo = exam.location.isNotEmpty
          ? '\n${l10n.locationLabel}: ${exam.location}'
          : '';
      final examTimeInfo = exam.timeString.isNotEmpty
          ? '\n${l10n.timeLabel}: ${exam.timeString}'
          : '';
      final daysText = daysBefore == 1
          ? l10n.tomorrow
          : l10n.daysLater(daysBefore);
      try {
        await _scheduleNotification(
          id: currentId,
          channelId: 'exam_reminders',
          channelName: l10n.examReminder,
          channelDescription: l10n.examReminderDescription(daysBefore),
          title: l10n.examReminder,
          body: l10n.examReminderBody(
            exam.courseName,
            daysText,
            examTimeInfo,
            locationInfo,
          ),
          scheduledTime: notificationTime,
        );
        scheduledIds.add(currentId.toString());
      } catch (e) {
        debugPrint('Failed to schedule exam notification: $e');
      }
    }

    // Save scheduled IDs for efficient cancellation
    final prefs = await SharedPreferences.getInstance();
    await prefs.setStringList(_scheduledExamIdsKey, scheduledIds);
  }

  Future<void> cancelExamReminders() async {
    final prefs = await SharedPreferences.getInstance();
    final ids = prefs.getStringList(_scheduledExamIdsKey) ?? [];
    for (final idStr in ids) {
      final id = int.tryParse(idStr);
      if (id != null) await _plugin.cancel(id);
    }
    await prefs.setStringList(_scheduledExamIdsKey, []);
  }

  // --- Private Helpers ---

  DateTime? _parseExamDate(String timeString) {
    try {
      // Try formats like "2025-09-05 08:15~10:15" or "2025-09-05 08:15"
      if (timeString.length >= 10) {
        final dateStr = timeString.substring(0, 10);
        return DateTime.parse(dateStr);
      }
    } catch (_) {}
    return null;
  }

  Future<void> _scheduleNotification({
    required int id,
    required String channelId,
    required String channelName,
    required String channelDescription,
    required String title,
    required String body,
    required DateTime scheduledTime,
  }) async {
    final tzScheduledTime = tz.TZDateTime.from(scheduledTime, tz.local);

    final notificationDetails = NotificationDetails(
      android: AndroidNotificationDetails(
        channelId,
        channelName,
        channelDescription: channelDescription,
        importance: Importance.high,
        priority: Priority.high,
      ),
      iOS: const DarwinNotificationDetails(
        presentAlert: true,
        presentBadge: true,
        presentSound: true,
      ),
      macOS: const DarwinNotificationDetails(
        presentAlert: true,
        presentBadge: true,
        presentSound: true,
      ),
    );

    await _plugin.zonedSchedule(
      id,
      title,
      body,
      tzScheduledTime,
      notificationDetails,
      androidScheduleMode: AndroidScheduleMode.exactAllowWhileIdle,
      uiLocalNotificationDateInterpretation:
          UILocalNotificationDateInterpretation.absoluteTime,
    );
  }
}
