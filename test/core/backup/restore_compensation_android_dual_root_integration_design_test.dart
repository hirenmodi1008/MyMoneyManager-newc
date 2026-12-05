import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

void main() {
  group('Android dual-root integration design source contract', () {
    late String resolver;
    late String androidActivity;
    late String design;

    setUpAll(() async {
      resolver = await File(
        'lib/core/backup/restore_compensation_canonical_profile_path_resolver.dart',
      ).readAsString();
      androidActivity = await File(
        'android/app/src/main/kotlin/com/hirenmodi1008/mymoneymanager/MainActivity.kt',
      ).readAsString();
      design = await File(
        'android/RESTORE_DUAL_ROOT_ANDROID_INTEGRATION_DESIGN.md',
      ).readAsString();
    });

    test('canonical receipts path comes from the app documents resolver', () {
      expect(resolver, contains('getApplicationDocumentsDirectory'));
      expect(resolver, contains("'private_receipts'"));
      expect(resolver, contains('profileId.value'));
      expect(resolver, contains('followLinks: false'));
    });

    test('staging root comes from trusted Android Context', () {
      expect(androidActivity, contains('noBackupFilesDir'));
      expect(androidActivity, contains('restore_staging'));
    });

    test('does not claim documents directory equals filesDir without proof',
        () {
      expect(design, contains('does not itself prove'));
      expect(design, contains('must not submit absolute paths'));
    });

    test('JNI and transaction execution remain design-only', () {
      expect(design, contains('No dual-root JNI method was added'));
      expect(design, contains('No directory rename'));
      expect(androidActivity, isNot(contains('nativeInspectDualRoot')));
    });
  });
}
