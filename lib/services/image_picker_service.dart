import 'dart:async';
import 'dart:io';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/widgets.dart';
import 'package:image_picker/image_picker.dart';
import 'package:image_picker_android/image_picker_android.dart';
import 'package:image_picker_platform_interface/image_picker_platform_interface.dart'
    show ImagePickerPlatform;
import 'package:path_provider/path_provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'local_image_store.dart';
import 'theme_service.dart';

enum ImagePickTarget { avatar, background }

/// Only one picker may own the pending Android result at a time.
class ImagePickerService {
  ImagePickerService._();
  static final instance = ImagePickerService._();
  static const _pendingKey = 'pending_image_pick_target';
  bool _busy = false;

  Future<File?> pickImage(ImagePickTarget target) async {
    if (_busy) return null;
    _busy = true;
    try {
      final platform = ImagePickerPlatform.instance;
      if (platform is! ImagePickerAndroid) {
        final selection = await FilePicker.platform.pickFiles(
          type: FileType.image,
        );
        final path = selection?.files.single.path;
        return path == null ? null : await _save(target, path);
      }

      platform.useAndroidPhotoPicker = true;
      final prefs = await SharedPreferences.getInstance();
      try {
        if (!await prefs.setString(_pendingKey, target.name)) {
          throw StateError('Cannot persist image selection target');
        }
        final image = await ImagePicker().pickImage(
          source: ImageSource.gallery,
          requestFullMetadata: false,
        );
        if (image == null || prefs.get(_pendingKey) != target.name) return null;
        return await _saveAndroidCopy(target, image);
      } finally {
        await prefs.remove(_pendingKey);
      }
    } finally {
      _busy = false;
    }
  }

  /// Called before loading the theme, only in the foreground Flutter engine.
  Future<void> recoverLostImage() => _recover(afterResume: false);

  // A translucent Android picker can recreate the activity behind it before
  // the user confirms the selection. Don't consume the target on that launch.
  void _retryWhenVisible() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (WidgetsBinding.instance.lifecycleState == AppLifecycleState.resumed) {
        unawaited(_recover(afterResume: true));
        return;
      }
      late final AppLifecycleListener listener;
      listener = AppLifecycleListener(onResume: () {
        listener.dispose();
        unawaited(_recover(afterResume: true));
      });
    });
  }

  Future<void> _recover({required bool afterResume}) async {
    if (_busy || ImagePickerPlatform.instance is! ImagePickerAndroid) return;
    _busy = true;
    try {
      final prefs = await SharedPreferences.getInstance();
      final pending = prefs.get(_pendingKey);
      var deferred = false;
      try {
        var result = await ImagePicker().retrieveLostData();
        final target = ImagePickTarget.values
            .where((t) => t.name == pending)
            .firstOrNull;
        if (target == null) return;
        if (result.isEmpty && !afterResume) {
          _retryWhenVisible();
          deferred = true;
          return;
        }
        // The plugin copies the selected content URI on a worker thread.
        for (final ms in [100, 300, 700, 1400]) {
          if (!result.isEmpty) break;
          await Future<void>.delayed(Duration(milliseconds: ms));
          result = await ImagePicker().retrieveLostData();
        }
        final files = result.files;
        if (prefs.get(_pendingKey) != pending ||
            result.exception != null ||
            files == null ||
            files.length != 1) {
          return;
        }
        await _saveAndroidCopy(target, files.single);
      } finally {
        if (!deferred && pending != null) await prefs.remove(_pendingKey);
      }
    } catch (error) {
      // A stale picker result must never prevent the app from starting.
      debugPrint('Cannot recover selected image: ${error.runtimeType}');
    } finally {
      _busy = false;
    }
  }

  Future<File> _saveAndroidCopy(ImagePickTarget target, XFile image) async {
    try {
      return await _save(target, image.path);
    } finally {
      // Only remove a plugin-created copy inside our cache, never a gallery file.
      try {
        final cache = await getTemporaryDirectory();
        final file = File(image.path);
        final path = await file.resolveSymbolicLinks();
        if (path.startsWith('${await cache.resolveSymbolicLinks()}/')) {
          await file.delete();
        }
      } catch (_) {
        // The OS can evict temporary files independently.
      }
    }
  }

  Future<File> _save(ImagePickTarget target, String path) async {
    switch (target) {
      case ImagePickTarget.avatar:
        return LocalImageStore.avatar.save(path);
      case ImagePickTarget.background:
        return ThemeService().updateBackgroundImage(path);
    }
  }
}
