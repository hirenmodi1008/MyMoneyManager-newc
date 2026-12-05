import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:my_money_manager/core/backup/atomic_json_file_writer.dart';

void main() {
  late Directory root;

  setUp(() async {
    root = await Directory.systemTemp.createTemp('mmm-atomic-json-');
  });

  tearDown(() async {
    if (await root.exists()) await root.delete(recursive: true);
  });

  test('writes complete JSON and renames pending file into destination',
      () async {
    final destination = File('${root.path}/recovery-marker.json');
    await AtomicJsonFileWriter().write(
      destination: destination,
      value: {'status': 'cleanup_completed', 'count': 3},
    );

    expect(await destination.exists(), isTrue);
    expect(jsonDecode(await destination.readAsString()), {
      'status': 'cleanup_completed',
      'count': 3,
    });
    expect(await File('${destination.path}.pending').exists(), isFalse);
  });

  test('does not overwrite when a pending file already exists', () async {
    final destination = File('${root.path}/recovery-marker.json');
    await destination.writeAsString('{"status":"old"}');
    await File('${destination.path}.pending').writeAsString('partial');

    await expectLater(
      AtomicJsonFileWriter().write(
        destination: destination,
        value: {'status': 'new'},
      ),
      throwsStateError,
    );

    expect(jsonDecode(await destination.readAsString()), {'status': 'old'});
    expect(
      await File('${destination.path}.pending').readAsString(),
      'partial',
    );
  });
}
