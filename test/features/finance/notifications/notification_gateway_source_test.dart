import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

void main() {
  test(
      'native notification adapter keeps permissions explicit and payload minimal',
      () {
    final source = File(
      'lib/features/finance/notifications/flutter_local_notifications_gateway.dart',
    ).readAsStringSync();
    expect(source, contains('requestAlertPermission: false'));
    expect(source, contains('requestNotificationsPermission()'));
    expect(source, contains('requestPermissions(alert: true'));
    expect(source, contains('AndroidScheduleMode.inexactAllowWhileIdle'));
    expect(source, contains("decoded['profile_id'] == profileId"));
    expect(source, contains('payload: jsonEncode(notification.payload)'));
    expect(source, contains('pendingNotificationRequests()'));
    expect(source, isNot(contains('amount_minor')));
    expect(source, isNot(contains('account_id')));
  });
}
