import 'dart:convert';
import 'dart:io';

import 'exclusive_file_writer.dart';

/// Writes JSON to a sibling temporary file and renames it into place.
///
/// Callers must hold the relevant profile maintenance lock. Rename
/// replacement semantics must be verified on every supported platform.
class AtomicJsonFileWriter {
  Future<void> write({
    required File destination,
    required Map<String, Object?> value,
  }) async {
    final parent = destination.parent;
    await parent.create(recursive: true);

    final temporary = File('${destination.path}.pending');
    if (await temporary.exists()) {
      throw StateError(
        'A pending marker write already exists. Preserve it and require recovery review.',
      );
    }

    try {
      final handle = await openExclusiveFileForWrite(temporary);
      try {
        await handle.writeString(jsonEncode(value));
        await handle.flush();
      } finally {
        await handle.close();
      }

      // Do not delete the existing destination first. If replacement rename
      // is unsupported, fail while retaining the original marker and pending
      // file for manual recovery rather than creating a marker-loss window.
      await temporary.rename(destination.path);
    } catch (_) {
      // Keep a pending file if one was created. It is evidence for manual
      // recovery and must not be silently discarded.
      rethrow;
    }
  }
}
