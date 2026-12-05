import 'dart:io';

import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

import 'restore_compensation_android_documents_directory_parity_probe.dart';

enum AndroidDocumentsDirectoryParityState {
  notAndroid,
  verified,
  mismatch,
  unavailable,
}

/// Resolves the actual path-provider documents directory and submits only that
/// candidate path to the controlled Android bridge. It never chooses or
/// supplies the trusted native root.
class RestoreCompensationAndroidDocumentsDirectoryParityVerifier {
  RestoreCompensationAndroidDocumentsDirectoryParityVerifier({
    RestoreCompensationAndroidDocumentsDirectoryParityProbe? probe,
    Future<Directory> Function()? documentsDirectoryProvider,
    bool Function()? isAndroid,
  })  : _probe = probe ??
            RestoreCompensationAndroidDocumentsDirectoryParityProbe(),
        _documentsDirectoryProvider =
            documentsDirectoryProvider ?? getApplicationDocumentsDirectory,
        _isAndroid = isAndroid ?? (() => Platform.isAndroid);

  final RestoreCompensationAndroidDocumentsDirectoryParityProbe _probe;
  final Future<Directory> Function() _documentsDirectoryProvider;
  final bool Function() _isAndroid;

  Future<AndroidDocumentsDirectoryParityVerification> verify() async {
    if (!_isAndroid()) {
      return const AndroidDocumentsDirectoryParityVerification(
        state: AndroidDocumentsDirectoryParityState.notAndroid,
      );
    }

    try {
      final documentsDirectory = await _documentsDirectoryProvider();
      final candidatePath = documentsDirectory.path;
      if (candidatePath.isEmpty || !p.isAbsolute(candidatePath)) {
        return const AndroidDocumentsDirectoryParityVerification(
          state: AndroidDocumentsDirectoryParityState.unavailable,
        );
      }

      final report = await _probe.inspect(
        documentsCandidatePath: candidatePath,
      );
      if (!report.available) {
        return const AndroidDocumentsDirectoryParityVerification(
          state: AndroidDocumentsDirectoryParityState.unavailable,
        );
      }
      if (!report.verifiedSameDirectory) {
        return AndroidDocumentsDirectoryParityVerification(
          state: AndroidDocumentsDirectoryParityState.mismatch,
          report: report,
        );
      }
      return AndroidDocumentsDirectoryParityVerification(
        state: AndroidDocumentsDirectoryParityState.verified,
        report: report,
      );
    } on Object {
      return const AndroidDocumentsDirectoryParityVerification(
        state: AndroidDocumentsDirectoryParityState.unavailable,
      );
    }
  }
}

class AndroidDocumentsDirectoryParityVerification {
  const AndroidDocumentsDirectoryParityVerification({
    required this.state,
    this.report,
  });

  final AndroidDocumentsDirectoryParityState state;
  final AndroidDocumentsDirectoryParityReport? report;

  bool get verified =>
      state == AndroidDocumentsDirectoryParityState.verified &&
      report?.verifiedSameDirectory == true;

  /// A parity check is evidence only. It never enables a restore transaction.
  bool get mayExecuteDirectoryTransaction => false;
}
