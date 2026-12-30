import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:image_picker_platform_interface/image_picker_platform_interface.dart';
import 'package:mysues/l10n/app_localizations.dart';
import 'package:mysues/screens/profile_edit_screen.dart';
import 'package:mysues/services/local_image_store.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../support/test_image_picker.dart';

void main() {
  testWidgets(
    'avatar uses single gallery picker and cancel keeps placeholder',
    (tester) async {
      SharedPreferences.setMockInitialValues({});
      final original = ImagePickerPlatform.instance;
      final picker = TestImagePicker();
      ImagePickerPlatform.instance = picker;
      final directory = await tester.runAsync(
        () => Directory.systemTemp.createTemp('picker_avatar'),
      );
      LocalImageStore.documentsDirectoryOverride = () async => directory!;
      addTearDown(() => directory!.delete(recursive: true));
      addTearDown(() {
        ImagePickerPlatform.instance = original;
        LocalImageStore.documentsDirectoryOverride = null;
      });
      await tester.pumpWidget(
        const MaterialApp(
          locale: Locale('zh'),
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          home: ProfileEditScreen(
            name: 'Test',
            studentId: '123',
            defaultMajor: '',
            defaultCollege: '',
            defaultClass: '',
          ),
        ),
      );
      await tester.tap(find.text('头像'));
      await tester.pump();
      expect(picker.source, ImageSource.gallery);
      expect(picker.useAndroidPhotoPicker, isTrue);
      expect(
        tester.widget<CircleAvatar>(find.byType(CircleAvatar)).backgroundImage,
        isNull,
      );
      expect(find.byType(SnackBar), findsNothing);
    },
  );
}
