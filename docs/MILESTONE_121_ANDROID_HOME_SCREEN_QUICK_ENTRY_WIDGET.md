# Milestone 121: Android Home Screen Quick Entry Widget

## Delivered

- Added an Android AppWidgetProvider and launcher widget layout.
- The widget exposes three shortcuts: Income, Expense, and Transfer.
- Each shortcut launches the existing app and requests its matching transaction-entry screen.
- Cold-start widget requests are consumed through a private MethodChannel method.
- Warm-start widget requests are forwarded through the MethodChannel and handled by the Flutter app.
- Both native and Dart layers restrict navigation to the three existing transaction-entry routes.
- The widget does not access the database, display balances, or create transactions. The user must unlock the app and save the transaction through the existing screen.

## Add the widget to Android

1. Install the app on an Android device.
2. Long-press an empty area on the home screen.
3. Open **Widgets**.
4. Find **My Money Manager** and drag **Quick Entry** onto the home screen.
5. Tap Income, Expense, or Transfer. The app opens the matching entry screen.

Launcher wording and placement can differ by Android manufacturer.

## Platform scope

This is an Android home-screen widget. iOS home-screen widgets are not included in this milestone. The widget is registered with Android's AppWidget framework and uses native Kotlin/RemoteViews; the main application and transaction forms remain Flutter.

## Security and behavior

- No account, category, amount, balance, or transaction data is exposed in the launcher widget.
- A widget tap only opens an allowlisted in-app route.
- The normal profile lock and transaction validation remain in force.
- Tapping the widget never saves a transaction automatically.

## Validation and limitations

Source-contract tests check the manifest registration, layout actions, allowlisted routes, and bridge wiring. Flutter/Dart SDK, Android Gradle build, emulator, launcher placement, cold/warm activity delivery, and physical-device tests were unavailable in the build environment and are not claimed as completed.
