import 'package:flutter_test/flutter_test.dart';
import 'package:my_money_manager/core/backup/restore_compensation_android_documents_directory_parity_probe.dart';

void main() {
  group('Flutter-only Android documents directory parity probe', () {
    final probe = RestoreCompensationAndroidDocumentsDirectoryParityProbe();

    test('rejects a relative candidate', () async {
      await expectLater(
        probe.inspect(documentsCandidatePath: 'relative/path'),
        throwsArgumentError,
      );
    });

    test('fails closed without invoking a native platform bridge', () async {
      final report = await probe.inspect(
        documentsCandidatePath: '/data/user/0/app/files',
      );

      expect(report.available, isFalse);
      expect(report.verifiedSameDirectory, isFalse);
      expect(report.trustedDeviceId, isNull);
      expect(report.candidateDeviceId, isNull);
    });
  });
}
