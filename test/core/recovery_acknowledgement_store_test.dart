import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:my_money_manager/core/security/recovery_acknowledgement_store.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  const channel = MethodChannel('plugins.it_nomads.com/flutter_secure_storage');
  final values = <String, String>{};
  setUp(() {
    values.clear();
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, (call) async {
      final args = Map<String, Object?>.from(call.arguments as Map);
      final key = args['key'] as String;
      switch (call.method) {
        case 'read':
          return values[key];
        case 'write':
          values[key] = args['value'] as String;
          return null;
        case 'delete':
          values.remove(key);
          return null;
        default:
          throw PlatformException(code: 'unimplemented');
      }
    });
  });
  tearDown(() {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, null);
  });
  test('acknowledgement starts false and persists true', () async {
    final store = RecoveryAcknowledgementStore();
    expect(await store.isAcknowledged(), isFalse);
    await store.markAcknowledged();
    expect(await store.isAcknowledged(), isTrue);
  });
  test('explicit recovery reset clears only the acknowledgement marker',
      () async {
    final store = RecoveryAcknowledgementStore();
    await store.markAcknowledged();
    await store.clearForRecoveryReset();
    expect(await store.isAcknowledged(), isFalse);
  });
}
