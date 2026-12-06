# Notification Settings and Troubleshooting UI

આ milestone માં recurring reminders screen પરથી ખુલતી Notification Diagnostics screen ઉમેરાઈ છે.

## Screen access

Recurring & Reminders screen માં notification bell પાસે diagnostics icon છે. તેને પસંદ કરવાથી route `/notifications/diagnostics` ખુલે છે.

## Screen માં શું દેખાય છે?

- Device notification permission status.
- Permission ફરી check કરવાની action.
- Permission ન હોય ત્યારે user-initiated permission request.
- આ app session માં નોંધાયેલા recent diagnostic events.
- Event operation, outcome, local date/time અને item count.
- Diagnostic buffer clear કરવાની action.

## Privacy

UI profile ID, recurring rule ID, notification ID, amount, account name, notification title/body અથવા exception message બતાવતું નથી. Diagnostics in-memory છે અને app process બંધ થાય ત્યારે ગુમ થાય છે.

## Run validation

```bash
flutter test test/features/finance/notifications
flutter analyze
```

## મર્યાદાઓ

- Permission status માત્ર OS permission દર્શાવે છે. Reminder ખરેખર schedule થયો કે notification ચોક્કસ સમયે પહોંચશે તેની ખાતરી નથી.
- Android battery restrictions, reboot behavior, force-stop અને OEM background policies માટે device QA જરૂરી છે.
- Screen માં pending notification count અથવા exact next delivery time બતાવાતું નથી, કારણ કે હાલ platform gateway તે વિગતો safe, reliable રીતે expose કરતું નથી.
- Flutter SDK અહીં ઉપલબ્ધ ન હોવાથી Dart/Flutter tests અને UI build execute કરી શક્યા નથી.
