# Monthly Financial Report CSV Export

## Scope

Adds CSV export for the currently selected monthly report.

## Export contents

- Month and currency code.
- Income, expense, and net cash-flow summary rows.
- Income and expense transaction counts.
- Expense-by-category rows, amounts, and transaction counts.
- Raw minor-unit integer alongside the two-decimal display amount.

Each currency is exported independently. No exchange-rate lookup or currency
conversion is performed.

## File handling

- Uses the platform save-file picker and `.csv` extension.
- Includes a UTF-8 BOM for spreadsheet compatibility.
- Uses quoted/escaped text cells.
- Neutralizes user-controlled text cells that begin with spreadsheet formula
  trigger characters (`=`, `+`, `-`, `@`, tab, or carriage return).
- Export is disabled while loading, after a report error, or when there is no
  report data.
- Cancelling the picker does not claim a file was saved.

## Tests added

Source tests cover export fields, UTF-8 BOM, picker configuration, text-cell
formula neutralization, and export eligibility.

Flutter/Dart tests and Android/iOS builds have not been run in this environment.
