import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

void main() {
  group('Android documents parity probe source contract', () {
    late String activity;
    late String jni;
    late String core;
    late String backend;

    setUpAll(() async {
      activity = await File(
        'android/app/src/main/kotlin/com/hirenmodi1008/mymoneymanager/MainActivity.kt',
      ).readAsString();
      jni = await File(
        'android/app/src/main/cpp/restore_fs_inspector.cpp',
      ).readAsString();
      core = await File(
        'android/app/src/main/cpp/restore_fs_inspector_core.h',
      ).readAsString();
      backend = await File(
        'lib/core/backup/restore_compensation_android_descriptor_relative_backend.dart',
      ).readAsString();
    });

    test('candidate must match Context-derived filesDir canonical path', () {
      expect(activity, contains('filesDir.canonicalFile'));
      expect(activity,
          contains('candidate.canonicalFile != trustedDocumentsDirectory'));
      expect(activity, contains('Os.lstat(candidate.path)'));
    });

    test(
        'JNI opens both roots as no-follow directories and compares fstat identity',
        () {
      expect(jni, contains('nativeCompareDocumentsDirectoryIdentity'));
      expect(jni, contains('O_DIRECTORY | O_CLOEXEC | O_NOFOLLOW'));
      expect(core, contains('CompareDirectoryDescriptorIdentity'));
      expect(
          core, contains('result.trusted.st_ino == result.candidate.st_ino'));
    });

    test(
        'probe remains private and is not exposed as a MethodChannel capability',
        () {
      expect(activity, contains('private fun inspectDocumentsDirectoryParity'));
      expect(activity, isNot(contains('"inspectDocumentsDirectoryParity"')));
      expect(
          backend,
          contains(
              'state: AndroidDescriptorRelativeBackendState.notIntegrated'));
    });

    test('probe does not enable directory transaction execution', () {
      expect(
          backend, contains('canExecuteReceiptsDirectoryTransaction => false'));
    });
  });
}
