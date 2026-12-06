# Milestone 168: Finance Feature Localization

## Scope
Extended the English/Gujarati/Hindi catalogue to Reports, Budgets, Recurring & Reminders, Notification Settings, and TrackWallet CSV Import. Static screen labels, explanations, empty states, and confirmation copy use the existing `BuildContext.tr` extension.

## Safety
- No database schema or financial records are changed.
- Amounts, dates, currencies, account/category/party names, and imported descriptions remain data, not translated labels.
- TrackWallet import remains CSV-only; the PDF limitation warning is preserved.
- Recurring reminders remain prompts only and never post transactions automatically.
- Device notification permission and profile notification preferences remain separate.

## Validation
`test/tooling/test_finance_feature_localization.py` verifies screen wiring and safety-copy catalogue coverage. Flutter analyzer and Android/iOS builds require the Flutter SDK and remain separate validation steps.
