import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

void main() {
  test(
      'dashboard recent transfer displays both source and destination accounts',
      () {
    final source = File(
      'lib/features/dashboard/presentation/dashboard_screen.dart',
    ).readAsStringSync();

    expect(
        source,
        contains(
            "destinationAccount: _accountNames[row['destination_account_id']]"));
    expect(source,
        contains("kind == 'transfer' && destinationAccount.isNotEmpty"));
    expect(source, contains(r"'$account → $destinationAccount'"));
  });
}
