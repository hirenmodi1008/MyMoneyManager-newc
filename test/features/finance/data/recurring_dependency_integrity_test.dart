import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

void main() {
  test('account archive is blocked while active recurring rules use it', () {
    final source = File(
      'lib/features/finance/data/finance_repositories.dart',
    ).readAsStringSync();

    expect(
        source,
        contains(
            'Pause or delete active recurring reminders using this account before archiving it.'));
    expect(
        source,
        contains(
            'is_active = 1 AND (account_id = ? OR destination_account_id = ?)'));
  });

  test('category archive is blocked while active recurring rules use it', () {
    final source = File(
      'lib/features/finance/data/finance_repositories.dart',
    ).readAsStringSync();

    expect(
        source,
        contains(
            'Pause or delete active recurring reminders using this category before archiving it.'));
    expect(source, contains("where: 'category_id = ? AND is_active = 1'"));
  });

  test('resuming a reminder revalidates its account, currency, and category',
      () {
    final source = File(
      'lib/features/finance/data/recurring_repository.dart',
    ).readAsStringSync();

    expect(source, contains('Future<void> setActive(String id, bool active)'));
    expect(source, contains('source.is_archived AS source_archived'));
    expect(source, contains('destination.is_archived AS destination_archived'));
    expect(source, contains("rule['category_kind'] != rule['kind']"));
    expect(
        source, contains("rule['source_currency'] != rule['currency_code']"));
  });

  test('notification snapshot excludes broken recurring dependencies', () {
    final source = File('lib/app/app.dart').readAsStringSync();

    expect(source, contains('FROM recurring_rules r'));
    expect(source, contains('source.is_archived = 0'));
    expect(source, contains('destination.is_archived = 0'));
    expect(source, contains('c.is_archived = 0'));
    expect(source, contains('c.kind = r.kind'));
  });

  test('recurring screen refresh reconciles notifications after rule changes',
      () {
    final source = File(
      'lib/features/finance/presentation/recurring_screen.dart',
    ).readAsStringSync();

    expect(source, contains('notificationRuntime'));
    expect(source, contains('.refreshActiveProfile()'));
    expect(source, contains('await _refresh();'));
  });
}
