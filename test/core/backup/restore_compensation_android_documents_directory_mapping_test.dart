import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

void main() {
  group('Android documents directory mapping verification boundary', () {
    late String resolver;
    late String activity;
    late String pubspec;
    late String report;

    setUpAll(() async {
      resolver = await File(
        'lib/core/backup/restore_compensation_canonical_profile_path_resolver.dart',
      ).readAsString();
      activity = await File(
        'android/app/src/main/kotlin/com/hirenmodi1008/mymoneymanager/MainActivity.kt',
      ).readAsString();
      pubspec = await File('pubspec.yaml').readAsString();
      report = await File(
        'MILESTONE_51_ANDROID_DOCUMENTS_DIRECTORY_MAPPING_VERIFICATION.md',
      ).readAsString();
    });

    test('canonical resolver uses path provider documents API', () {
      expect(resolver, contains('getApplicationDocumentsDirectory'));
      expect(resolver, contains("'private_receipts'"));
    });

    test('Android staging root is Context-derived and separate', () {
      expect(activity, contains('noBackupFilesDir'));
      expect(activity, contains('restore_staging'));
    });

    test(
        'declared path_provider constraint is not treated as resolved plugin version',
        () {
      expect(pubspec, contains('path_provider: ^2.1.5'));
      expect(report, contains('does not include `pubspec.lock`'));
      expect(report, contains('does not claim that'));
    });

    test('native bridge remains unregistered and capability remains disabled',
        () {
      expect(activity, isNot(contains('nativeInspectDualRoot')));
      expect(
          report,
          contains(
              'No native documents-root adapter or JNI entry point was added'));
    });
  });
}
