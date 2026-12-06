import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:my_money_manager/core/backup/restore_compensation_native_capabilities.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  const channelName = 'test/restore_fs';

  test('parses capability response and keeps replacement disabled', () async {
    final channel = MethodChannel(channelName);
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(
            channel,
            (call) async => {
                  'platform': 'android',
                  'platformVersion': '15',
                  'nativeBridgeAvailable': true,
                  'atomicNoReplaceRename': false,
                  'durableFileSync': false,
                  'durableDirectorySync': false,
                  'nativeExclusiveLock': false,
                });
    final result = await RestoreCompensationNativeCapabilityProbe(
      channel: channel,
    ).inspect();
    expect(result.platform, 'android');
    expect(result.nativeBridgeAvailable, isTrue);
    expect(result.permitsDurableNoReplaceRename, isFalse);
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, null);
  });

  test('unknown or malformed flags fail closed', () {
    final result = RestoreFilesystemCapabilities.fromMap({
      'platform': 'ios',
      'platformVersion': 'unknown',
      'nativeBridgeAvailable': true,
      'atomicNoReplaceRename': 'true',
      'durableFileSync': 1,
      'durableDirectorySync': true,
    });
    expect(result.atomicNoReplaceRename, isFalse);
    expect(result.durableFileSync, isFalse);
    expect(result.nativeExclusiveLock, isFalse);
    expect(result.permitsDurableNoReplaceRename, isFalse);
  });

  test('staged file promotion validates names before native call', () async {
    final channel = MethodChannel('test/restore_fs_promote');
    var called = false;
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, (call) async {
      called = true;
      expect(call.method, 'promoteStagedFileNoReplace');
      return true;
    });
    final probe = RestoreCompensationNativeCapabilityProbe(channel: channel);
    await expectLater(
      probe.promoteStagedFileNoReplace(
        sourceName: '../escape.stage',
        destinationName: 'ready.ready',
      ),
      throwsArgumentError,
    );
    expect(called, isFalse);
    expect(
      await probe.promoteStagedFileNoReplace(
        sourceName: 'generation_1.stage',
        destinationName: 'generation_1.ready',
      ),
      isTrue,
    );
    expect(called, isTrue);
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, null);
  });

  test('interrupted promotion states are classified without mutation',
      () async {
    final channel = MethodChannel('test/restore_fs_recovery');
    Map<Object?, Object?> response = {
      'sourceExists': true,
      'sourceRegular': true,
      'destinationExists': true,
      'destinationRegular': true,
    };
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, (call) async => response);
    final probe = RestoreCompensationNativeCapabilityProbe(channel: channel);

    Future<StagedPromotionRecoveryState> inspect() async =>
        (await probe.inspectStagedPromotion(
          sourceName: 'generation.stage',
          destinationName: 'generation.ready',
        ))
            .state;

    expect(await inspect(), StagedPromotionRecoveryState.sourceAndDestination);
    response = {
      'sourceExists': true,
      'sourceRegular': true,
      'destinationExists': false,
      'destinationRegular': false,
    };
    expect(await inspect(), StagedPromotionRecoveryState.sourceOnly);
    response = {
      'sourceExists': false,
      'sourceRegular': false,
      'destinationExists': true,
      'destinationRegular': true,
    };
    expect(await inspect(), StagedPromotionRecoveryState.destinationOnly);
    response = {
      'sourceExists': false,
      'sourceRegular': false,
      'destinationExists': false,
      'destinationRegular': false,
    };
    expect(await inspect(), StagedPromotionRecoveryState.neither);
    response = {
      'sourceExists': true,
      'sourceRegular': false,
      'destinationExists': false,
      'destinationRegular': false,
    };
    expect(await inspect(), StagedPromotionRecoveryState.unsafeEntry);
    expect(
        (await probe.inspectStagedPromotion(
          sourceName: 'generation.stage',
          destinationName: 'generation.ready',
        ))
            .requiresManualReview,
        isTrue);
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, null);
  });

  test('inspection rejects path-like names before native call', () async {
    final channel = MethodChannel('test/restore_fs_recovery_invalid');
    var called = false;
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, (call) async {
      called = true;
      return <String, Object?>{};
    });
    await expectLater(
      RestoreCompensationNativeCapabilityProbe(channel: channel)
          .inspectStagedPromotion(
        sourceName: '../bad.stage',
        destinationName: 'safe.ready',
      ),
      throwsArgumentError,
    );
    expect(called, isFalse);
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, null);
  });

  test('missing native method returns unsupported capabilities', () async {
    final channel = MethodChannel('test/restore_fs_missing');
    final result = await RestoreCompensationNativeCapabilityProbe(
      channel: channel,
    ).inspect();
    expect(result.nativeBridgeAvailable, isFalse);
    expect(result.permitsDurableNoReplaceRename, isFalse);
  });
}
