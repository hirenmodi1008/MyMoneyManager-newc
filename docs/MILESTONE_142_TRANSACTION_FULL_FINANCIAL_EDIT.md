# Milestone 142: Full financial transaction editing

## Main Money Manager workflow
This milestone improves a core daily workflow: correcting a transaction recorded against the wrong account or category.

## Included
- Income and expense transactions can change their active source account and category.
- Transfers can change both source and destination accounts.
- Transaction type remains unchanged during edit.
- Amount, local date/time, note, account, destination account, and category are saved together.
- Source account must be active and match transaction currency.
- Transfer destination must be active, distinct from source, and match transaction currency.
- Transfers cannot have a category.
- Income/expense category, when selected, must be active and match transaction kind.
- The repository revalidates all references inside the database transaction.
- A financial-details-updated audit event is written atomically with the transaction update.
- Existing account balances and reports are derived from transaction rows, so they recalculate from the updated links without a separate balance cache update.

## Not included
- Changing transaction kind (income to expense or transfer). This remains intentionally outside this edit flow because it requires a separate explicit conversion workflow.
- Editing an archived account/category association. Choose an active account/category or clear the category when editing.
- Changing currency during an edit.

## Validation
Python source-contract tests cover the edit fields, transactional update, audit event, account/category guards, and transfer rules. Flutter/Dart SDK is unavailable in this environment, so Dart analyzer, Flutter widget/runtime tests, platform builds, and device tests remain pending.
