# Notification Delivery Diagnostics Milestone

આ milestone notification reconciliation માટે privacy-safe diagnostic event buffer ઉમેરે છે.

## શું નોંધાય છે?

- Reconciliation શરૂ થયું કે સફળ/નિષ્ફળ થયું.
- OS notification permission ઉપલબ્ધ છે કે denied.
- Schedule અને cancel operation સફળ થયું કે નિષ્ફળ.
- Operation દીઠ item count.

## શું નોંધાતું નથી?

Diagnostic event માં profile ID, recurring rule ID, notification ID, notification payload, amount, account details, title/body અથવા exception message સંગ્રહાતાં નથી. Operation અને outcome માત્ર allow-listed values છે.

## Retention અને access

- Default buffer છેલ્લાં 100 events જ memory માં રાખે છે.
- Capacity 1 થી 1000 વચ્ચે configure કરી શકાય છે.
- `events` read-only snapshot આપે છે.
- `clear()` દ્વારા retained events કાઢી શકાય છે.
- App process બંધ થયા પછી આ in-memory events જળવાતા નથી.
- આ milestone માં diagnostics export, cloud upload કે UI screen નથી.

Runtime માં diagnostics share કરી શકાય છે:

```dart
final diagnostics = NotificationDiagnostics();
final runtime = NotificationRuntime(
  gateway: gateway,
  loadSnapshot: loadSnapshot,
  diagnostics: diagnostics,
);
```

## Validation

```bash
flutter test test/features/finance/notifications
```

Test cases bounded retention, clear, allow-listed event values અને identifier leakage checks આવરી લે છે.

## મર્યાદા

Flutter SDK ઉપલબ્ધ ન હોવાથી Dart/Flutter tests અહીં execute કરી શક્યા નથી. Python tooling tests અને source-level validation જ ઉપલબ્ધ છે. Diagnostic success નો અર્થ OS notification delivery confirmed એવો નથી.
