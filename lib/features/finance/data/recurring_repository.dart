import '../../../core/database/profile_database.dart';
import '../../../core/profiles/profile_id.dart';
import '../domain/recurring_calendar.dart';

class RecurringRepository {
  RecurringRepository(this.profileId, this.database);
  final ProfileId profileId;
  final ProfileDatabaseHandle database;

  void _guard() {
    if (database.ownerProfileId != profileId) {
      throw StateError(
          'Database/profile mismatch. Refusing cross-profile access.');
    }
  }

  Future<List<Map<String, Object?>>> list({bool activeOnly = false}) async {
    _guard();
    return database.query(
      'recurring_rules',
      where: activeOnly ? 'is_active = ?' : null,
      whereArgs: activeOnly ? [1] : null,
      orderBy: 'next_due_at ASC',
    );
  }

  Future<void> create({
    required String id,
    required String title,
    required String kind,
    required int amountMinor,
    required String currencyCode,
    required String frequency,
    required DateTime nextDueAt,
    required String accountId,
    String? categoryId,
    String? destinationAccountId,
    String? note,
  }) async {
    _guard();
    if (title.trim().isEmpty || amountMinor <= 0) {
      throw ArgumentError('Enter a title and a positive amount.');
    }
    if (!const ['income', 'expense', 'transfer'].contains(kind) ||
        !const ['daily', 'weekly', 'monthly', 'yearly'].contains(frequency)) {
      throw ArgumentError('Invalid recurring rule.');
    }
    if (kind == 'transfer' &&
        (destinationAccountId == null || destinationAccountId == accountId)) {
      throw ArgumentError(
          'Choose a different destination account for a transfer.');
    }
    if (kind != 'transfer' && destinationAccountId != null) {
      throw ArgumentError('Destination account is only valid for transfers.');
    }

    final sourceRows = await database.query(
      'accounts',
      columns: ['id', 'currency_code', 'is_archived'],
      where: 'id = ?',
      whereArgs: [accountId],
      limit: 1,
    );
    if (sourceRows.isEmpty || sourceRows.first['is_archived'] == 1) {
      throw StateError(
          'Recurring reminder account does not exist or is archived.');
    }
    if (kind == 'transfer') {
      final destinationRows = await database.query(
        'accounts',
        columns: ['id', 'currency_code', 'is_archived'],
        where: 'id = ?',
        whereArgs: [destinationAccountId],
        limit: 1,
      );
      if (destinationRows.isEmpty ||
          destinationRows.first['is_archived'] == 1) {
        throw StateError('Transfer destination does not exist or is archived.');
      }
      if (sourceRows.first['currency_code'] !=
              destinationRows.first['currency_code'] ||
          sourceRows.first['currency_code'] != currencyCode) {
        throw StateError(
            'Transfer reminder accounts must use the same currency.');
      }
    } else if (sourceRows.first['currency_code'] != currencyCode) {
      throw StateError('Reminder currency must match its account currency.');
    }

    if (kind == 'transfer' && categoryId != null) {
      throw ArgumentError('Transfer reminders cannot have a category.');
    }
    if (kind != 'transfer') {
      if (categoryId == null) {
        throw ArgumentError(
            'Choose a category for income or expense reminders.');
      }
      final categoryRows = await database.query(
        'categories',
        columns: ['kind', 'is_archived'],
        where: 'id = ?',
        whereArgs: [categoryId],
        limit: 1,
      );
      if (categoryRows.isEmpty ||
          categoryRows.first['is_archived'] == 1 ||
          categoryRows.first['kind'] != kind) {
        throw StateError(
            'Reminder category must be an active category of the same type.');
      }
    }
    final now = DateTime.now().toUtc().toIso8601String();
    await database.insert('recurring_rules', {
      'id': id,
      'title': title.trim(),
      'kind': kind,
      'amount_minor': amountMinor,
      'currency_code': currencyCode,
      'frequency': frequency,
      'next_due_at': nextDueAt.toUtc().toIso8601String(),
      'account_id': accountId,
      'category_id': categoryId,
      'destination_account_id': destinationAccountId,
      'note': note,
      'is_active': 1,
      'created_at': now,
      'updated_at': now,
    });
  }

  Future<void> updateDetails({
    required String id,
    required String title,
    required int amountMinor,
    required String frequency,
    required DateTime nextDueAt,
  }) async {
    _guard();
    if (title.trim().isEmpty || amountMinor <= 0) {
      throw ArgumentError('Enter a title and a positive amount.');
    }
    if (!const ['daily', 'weekly', 'monthly', 'yearly'].contains(frequency)) {
      throw ArgumentError('Invalid recurring frequency.');
    }
    final changed = await database.update(
      'recurring_rules',
      {
        'title': title.trim(),
        'amount_minor': amountMinor,
        'frequency': frequency,
        'next_due_at': nextDueAt.toUtc().toIso8601String(),
        'updated_at': DateTime.now().toUtc().toIso8601String(),
      },
      where: 'id = ?',
      whereArgs: [id],
    );
    if (changed == 0) throw StateError('Recurring reminder not found.');
  }

  Future<void> updateNextDueAt(String id, DateTime nextDueAt) async {
    _guard();
    final changed = await database.update(
      'recurring_rules',
      {
        'next_due_at': nextDueAt.toUtc().toIso8601String(),
        'updated_at': DateTime.now().toUtc().toIso8601String(),
      },
      where: 'id = ?',
      whereArgs: [id],
    );
    if (changed == 0) throw StateError('Recurring reminder not found.');
  }

  static DateTime nextOccurrence(DateTime due, String frequency) =>
      RecurringCalendar.nextOccurrence(due, frequency);

  Future<Map<String, Object?>> notificationPreferences() async {
    _guard();
    final rows = await database.query(
      'notification_preferences',
      where: 'id = ?',
      whereArgs: [1],
      limit: 1,
    );
    if (rows.isEmpty) {
      throw StateError('Notification preferences are not initialized.');
    }
    return rows.first;
  }

  Future<void> updateNotificationPreferences({
    required bool enabled,
    required int leadMinutes,
    required bool dailySummaryEnabled,
    required String dailySummaryTime,
    int budgetWarningPercent = 80,
    int budgetLimitPercent = 100,
  }) async {
    _guard();
    if (!const [0, 5, 10, 15, 30, 60, 1440].contains(leadMinutes)) {
      throw ArgumentError('Unsupported notification lead time.');
    }
    final match = RegExp(r'^(?:[01]\d|2[0-3]):[0-5]\d$');
    if (!match.hasMatch(dailySummaryTime)) {
      throw ArgumentError('Daily summary time must use HH:mm.');
    }
    if (budgetWarningPercent < 1 ||
        budgetWarningPercent >= budgetLimitPercent ||
        budgetLimitPercent > 100) {
      throw ArgumentError(
        'Budget warning threshold must be 1-99 and lower than the limit threshold (maximum 100).',
      );
    }
    final changed = await database.update(
      'notification_preferences',
      {
        'enabled': enabled ? 1 : 0,
        'lead_minutes': leadMinutes,
        'daily_summary_enabled': dailySummaryEnabled ? 1 : 0,
        'daily_summary_time': dailySummaryTime,
        'budget_warning_percent': budgetWarningPercent,
        'budget_limit_percent': budgetLimitPercent,
        'updated_at': DateTime.now().toUtc().toIso8601String(),
      },
      where: 'id = ?',
      whereArgs: [1],
    );
    if (changed == 0) {
      throw StateError('Notification preferences are not initialized.');
    }
  }

  Future<void> setActive(String id, bool active) async {
    _guard();
    if (active) {
      final rows = await database.rawQuery('''
        SELECT r.kind, r.currency_code, r.account_id,
               r.destination_account_id, r.category_id,
               source.currency_code AS source_currency,
               source.is_archived AS source_archived,
               destination.currency_code AS destination_currency,
               destination.is_archived AS destination_archived,
               c.kind AS category_kind,
               c.is_archived AS category_archived
        FROM recurring_rules r
        LEFT JOIN accounts source ON source.id = r.account_id
        LEFT JOIN accounts destination ON destination.id = r.destination_account_id
        LEFT JOIN categories c ON c.id = r.category_id
        WHERE r.id = ?
        LIMIT 1
      ''', [id]);
      if (rows.isEmpty) throw StateError('Recurring reminder not found.');
      final rule = rows.first;
      if (rule['source_currency'] == null ||
          rule['source_archived'] == 1 ||
          rule['source_currency'] != rule['currency_code']) {
        throw StateError(
          'The reminder source account is missing, archived, or has a different currency. Update the reminder before resuming it.',
        );
      }
      if (rule['kind'] == 'transfer') {
        if (rule['destination_currency'] == null ||
            rule['destination_archived'] == 1 ||
            rule['destination_currency'] != rule['currency_code']) {
          throw StateError(
            'The transfer destination is missing, archived, or has a different currency. Update the reminder before resuming it.',
          );
        }
      } else if (rule['category_id'] == null ||
          rule['category_kind'] != rule['kind'] ||
          rule['category_archived'] == 1) {
        throw StateError(
          'The reminder category is missing, archived, or has a different type. Update the reminder before resuming it.',
        );
      }
    }
    final changed = await database.update(
      'recurring_rules',
      {
        'is_active': active ? 1 : 0,
        'updated_at': DateTime.now().toUtc().toIso8601String(),
      },
      where: 'id = ?',
      whereArgs: [id],
    );
    if (changed == 0) throw StateError('Recurring reminder not found.');
  }

  Future<void> delete(String id) async {
    _guard();
    await database.delete('recurring_rules', where: 'id = ?', whereArgs: [id]);
  }
}
