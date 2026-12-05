# Recurring Reminder Category & Account Validation

## Added

- Recurring income reminders can select an active income category.
- Recurring expense reminders can select an active expense category.
- Transfer reminders can select a distinct destination account.
- Transfer destination choices are filtered to accounts with the same currency as the source.
- The selected account's currency is shown in the amount field and stored with the reminder instead of always forcing INR.
- Repository validation checks that source and destination accounts exist, are active, and use the same currency.
- Repository validation checks that income/expense categories exist, are active, and match the reminder kind.
- Transfer reminders reject categories.

## Safety behavior

Recurring rules remain reminders only. Creating or viewing a reminder never posts a transaction or changes account balances. The user must still create and confirm the actual transaction separately.

## Tests added

Source-level tests cover category loading, transfer destination filtering, currency checks, and category/account validation.

Flutter/Dart tests, analyzer, and Android/iOS builds have not been run because Flutter/Dart SDKs are unavailable in this environment.
