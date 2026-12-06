import 'dart:io';
import 'package:flutter_test/flutter_test.dart';

void main() {
  final source =
      File('lib/features/finance/data/encrypted_attachment_service.dart')
          .readAsStringSync();
  final start = source.indexOf('Future<void> add({');
  final end = source.indexOf('Future<Uint8List> read(', start);
  final addBlock = source.substring(start, end);

  test('fallible metadata is prepared before destination file creation', () {
    final id = addBlock.indexOf('final id = _randomId();');
    final timestamp = addBlock.indexOf(
      'final createdAt = DateTime.now().toUtc().toIso8601String();',
    );
    final write = addBlock.indexOf(
      'await destination.writeAsBytes(payload, flush: true);',
    );
    expect(id, greaterThanOrEqualTo(0));
    expect(timestamp, greaterThanOrEqualTo(0));
    expect(write, greaterThanOrEqualTo(0));
    expect(id, lessThan(write));
    expect(timestamp, lessThan(write));
  });

  test('database failure cleanup follows the destination write handler', () {
    final write = addBlock.indexOf(
      'await destination.writeAsBytes(payload, flush: true);',
    );
    final database = addBlock.indexOf(
      '// The attachment row and its audit event are one logical operation.',
      write,
    );
    expect(write, greaterThanOrEqualTo(0));
    expect(database, greaterThan(write));
    expect(addBlock.substring(write, database), isNot(contains('_randomId()')));
  });
}
