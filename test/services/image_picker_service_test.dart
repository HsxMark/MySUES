import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:image_picker_platform_interface/image_picker_platform_interface.dart';
import 'package:mysues/services/image_picker_service.dart';
import 'package:mysues/services/local_image_store.dart';
import 'package:mysues/services/theme_service.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../support/test_image_picker.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  final original = ImagePickerPlatform.instance;
  final service = ImagePickerService.instance;
  const pending = 'pending_image_pick_target';
  late TestImagePicker picker;
  late SharedPreferences prefs;
  late Directory directory;
  late File source;

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    prefs = await SharedPreferences.getInstance();
    directory = await Directory.systemTemp.createTemp('mysues_picker_test');
    LocalImageStore.documentsDirectoryOverride = () async => directory;
    source = File('${directory.path}/photo.png');
    await source.writeAsBytes(
      base64Decode(
        'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAADUlEQVR42mP8z8BQ'
        'DwAEhQGAhKmMIQAAAABJRU5ErkJggg==',
      ),
    );
    picker = TestImagePicker();
    ImagePickerPlatform.instance = picker;
  });
  tearDown(() async {
    ImagePickerPlatform.instance = original;
    ThemeService().resetAfterExternalClear();
    LocalImageStore.documentsDirectoryOverride = null;
    await directory.delete(recursive: true);
  });

  test(
    'gallery single pick saves a private copy and locks the destination',
    () async {
      final selection = Completer<XFile?>();
      final opened = Completer<void>();
      picker.select = () {
        opened.complete();
        return selection.future;
      };
      final result = service.pickImage(ImagePickTarget.avatar);
      await opened.future;
      expect(picker.source, ImageSource.gallery);
      expect(picker.useAndroidPhotoPicker, isTrue);
      expect(prefs.get(pending), 'avatar');
      expect(await service.pickImage(ImagePickTarget.background), isNull);
      selection.complete(XFile(source.path));
      final saved = await result;
      expect(saved!.path, isNot(source.path));
      expect((await LocalImageStore.avatar.load())!.path, saved.path);
      expect(await LocalImageStore.background.load(), isNull);
      expect(prefs.containsKey(pending), isFalse);
      expect(await source.exists(), isTrue);
    },
  );

  test(
    'cancel and picker errors retain the original and release the lock',
    () async {
      final old = await LocalImageStore.avatar.save(source.path);
      expect(await service.pickImage(ImagePickTarget.avatar), isNull);
      picker.select = () async => throw StateError('picker unavailable');
      await expectLater(
        service.pickImage(ImagePickTarget.avatar),
        throwsStateError,
      );
      expect(prefs.containsKey(pending), isFalse);
      expect((await LocalImageStore.avatar.load())!.path, old.path);
      picker.select = () async => XFile(source.path);
      final background = await service.pickImage(ImagePickTarget.background);
      expect(ThemeService().backgroundImagePath, background!.path);
    },
  );

  testWidgets('an empty result behind the picker waits for resume and retry', (
    tester,
  ) async {
    await prefs.setString(pending, 'background');
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
    await service.recoverLostImage();
    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(seconds: 4));
    expect(prefs.get(pending), 'background');
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await tester.pump();
    expect(prefs.get(pending), 'background');
    picker.lost = LostDataResponse(files: []);
    await tester.pump(const Duration(milliseconds: 100));
    expect(prefs.containsKey(pending), isFalse);
    expect(ThemeService().backgroundImagePath, isNull);
  });

  for (final target in ImagePickTarget.values) {
    test(
      'recovers ${target.name} only once without updating the other image',
      () async {
        final avatar = target == ImagePickTarget.avatar;
        final store = avatar
            ? LocalImageStore.avatar
            : LocalImageStore.background;
        final other = avatar
            ? LocalImageStore.background
            : LocalImageStore.avatar;
        final untouched = await other.save(source.path);
        await prefs.setString(pending, target.name);
        picker.lost = LostDataResponse(files: [XFile(source.path)]);
        await service.recoverLostImage();
        final saved = await store.load();
        expect(saved, isNotNull);
        expect(prefs.containsKey(pending), isFalse);
        await service.recoverLostImage();
        expect((await store.load())!.path, saved!.path);
        expect((await other.load())!.path, untouched.path);
        if (!avatar) expect(ThemeService().backgroundImagePath, saved.path);
      },
    );
  }

  test(
    'missing, ambiguous and invalid recovery data never replace an image',
    () async {
      final old = await LocalImageStore.avatar.save(source.path);
      final image = XFile(source.path);
      for (final files in [
        <XFile>[],
        [image, image],
        [XFile('missing-file')],
      ]) {
        await prefs.setString(pending, 'avatar');
        picker.lost = LostDataResponse(files: files);
        await service.recoverLostImage();
        expect(prefs.containsKey(pending), isFalse);
      }
      await prefs.setString(pending, 'unknown');
      picker.lost = LostDataResponse(files: [image]);
      await service.recoverLostImage();
      await prefs.clear();
      await service.recoverLostImage();
      expect((await LocalImageStore.avatar.load())!.path, old.path);
      expect(await LocalImageStore.background.load(), isNull);
    },
  );
}
