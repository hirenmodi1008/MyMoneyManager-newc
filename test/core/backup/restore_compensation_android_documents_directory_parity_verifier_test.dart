import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:my_money_manager/core/backup/restore_compensation_android_documents_directory_parity_probe.dart';
import 'package:my_money_manager/core/backup/restore_compensation_android_documents_directory_parity_verifier.dart';

class _FakeProbe
    implements RestoreCompensationAndroidDocumentsDirectoryParityProbe {
  _FakeProbe(this.report);
  final AndroidDocumentsDirectoryParityReport report;
  String? receivedPath;

  @override
  Future<AndroidDocumentsDirectoryParityReport> inspect({
    required String documentsCandidatePath,
  }) async {
    receivedPath = documentsCandidatePath;
    return report;
  }
}

void main() {
  group('Android documents directory parity verifier', () {
    test('does not invoke provider or bridge on non-Android platforms',
        () async {
      var providerCalled = false;
      final verifier =
          RestoreCompensationAndroidDocumentsDirectoryParityVerifier(
        isAndroid: () => false,
        documentsDirectoryProvider: () async {
          providerCalled = true;
          throw StateError('must not be called');
        },
      );

      final result = await verifier.verify();
      expect(result.state, AndroidDocumentsDirectoryParityState.notAndroid);
      expect(providerCalled, isFalse);
      expect(result.mayExecuteDirectoryTransaction, isFalse);
    });

    test('uses the resolved path-provider directory as candidate', () async {
      final directory = Directory('/app/documents');
      final probe = _FakeProbe(const AndroidDocumentsDirectoryParityReport(
        available: true,
        sameDirectoryObject: true,
        trustedDeviceId: 7,
        trustedInode: 90,
        candidateDeviceId: 7,
        candidateInode: 90,
        errorNumber: 0,
      ));
      final verifier =
          RestoreCompensationAndroidDocumentsDirectoryParityVerifier(
        isAndroid: () => true,
        documentsDirectoryProvider: () async => directory,
        probe: probe,
      );

      final result = await verifier.verify();
      expect(probe.receivedPath, directory.path);
      expect(result.state, AndroidDocumentsDirectoryParityState.verified);
      expect(result.verified, isTrue);
      expect(result.mayExecuteDirectoryTransaction, isFalse);
    });

    test('reports mismatch when native identity differs', () async {
      final probe = _FakeProbe(const AndroidDocumentsDirectoryParityReport(
        available: true,
        sameDirectoryObject: false,
        trustedDeviceId: 7,
        trustedInode: 90,
        candidateDeviceId: 7,
        candidateInode: 91,
        errorNumber: 0,
      ));
      final verifier =
          RestoreCompensationAndroidDocumentsDirectoryParityVerifier(
        isAndroid: () => true,
        documentsDirectoryProvider: () async => Directory('/app/documents'),
        probe: probe,
      );

      final result = await verifier.verify();
      expect(result.state, AndroidDocumentsDirectoryParityState.mismatch);
      expect(result.verified, isFalse);
    });

    test('fails closed when provider resolution throws', () async {
      final verifier =
          RestoreCompensationAndroidDocumentsDirectoryParityVerifier(
        isAndroid: () => true,
        documentsDirectoryProvider: () async =>
            throw FileSystemException('documents unavailable'),
      );

      final result = await verifier.verify();
      expect(result.state, AndroidDocumentsDirectoryParityState.unavailable);
      expect(result.verified, isFalse);
    });

    test('fails closed when native bridge reports unavailable', () async {
      final probe = _FakeProbe(
        const AndroidDocumentsDirectoryParityReport.unavailable(),
      );
      final verifier =
          RestoreCompensationAndroidDocumentsDirectoryParityVerifier(
        isAndroid: () => true,
        documentsDirectoryProvider: () async => Directory('/app/documents'),
        probe: probe,
      );

      final result = await verifier.verify();
      expect(result.state, AndroidDocumentsDirectoryParityState.unavailable);
      expect(result.verified, isFalse);
    });
  });
}
