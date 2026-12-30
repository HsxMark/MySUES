import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mysues/l10n/app_localizations.dart';
import 'package:mysues/screens/settings/notifications_screen.dart';
import 'package:mysues/services/notification_service.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  testWidgets('presets, invalid inputs, custom minutes and cancel', (
    tester,
  ) async {
    SharedPreferences.setMockInitialValues({
      'notification_course_reminder': true,
    });
    await tester.pumpWidget(
      const MaterialApp(
        locale: Locale('zh'),
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: NotificationsScreen(),
      ),
    );
    await tester.pumpAndSettle();
    Future<void> tap(String label) async {
      final target = find.text(label).last;
      await tester.ensureVisible(target);
      await tester.tap(target);
      await tester.pumpAndSettle();
    }

    expect(find.text('提前 15 分钟'), findsOneWidget);
    await tap('提前提醒时间');
    for (final value in [5, 10, 15, 20, 30, 45, 60]) {
      expect(find.text('提前 $value 分钟'), findsWidgets);
    }
    await tap('提前 30 分钟');
    await tap('确定');
    expect(await NotificationService().getCourseReminderMinutes(), 30);
    await tap('提前提醒时间');
    await tap('自定义时间');
    for (final value in ['', '0', '-1', '121', '1.5', '0x10']) {
      await tester.enterText(find.byType(TextFormField), value);
      await tester.pump();
      expect(
        tester
            .widget<TextButton>(find.widgetWithText(TextButton, '确定'))
            .onPressed,
        isNull,
      );
    }
    await tester.enterText(find.byType(TextFormField), '17');
    await tester.pumpAndSettle();
    await tap('确定');
    expect(find.text('提前 17 分钟'), findsOneWidget);
    await tap('提前提醒时间');
    await tap('提前 5 分钟');
    await tap('取消');
    expect(await NotificationService().getCourseReminderMinutes(), 17);
  });
}
