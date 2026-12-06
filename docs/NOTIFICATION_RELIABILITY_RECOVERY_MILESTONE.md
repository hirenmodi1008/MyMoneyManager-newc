# Notification Reliability and Recovery

આ milestone notification reconciliation ને failure સામે વધુ સુરક્ષિત બનાવે છે.

## મુખ્ય સુધારો

પહેલાં reconciliation stale notification IDs cancel કરીને પછી નવી desired notifications schedule કરતું હતું. જો નવી scheduling વચ્ચે failure આવે, તો જૂની reminder notification પહેલેથી cancel થઈ ગઈ હોઈ શકે.

હવે ક્રમ બદલ્યો છે:

1. Desired notifications deterministic IDs સાથે schedule/update થાય છે.
2. બધી desired schedules સફળ થયા પછી જ stale IDs cancel થાય છે.
3. કોઈ schedule નિષ્ફળ જાય તો stale notifications cancel થતી નથી.
4. આગળના app resume અથવા profile refresh પર reconciliation ફરીથી ચલાવી શકાય છે.

આ retry-safe બનાવે છે કારણ કે notification IDs deterministic છે અને એ જ ID ફરી schedule કરવાથી duplicate ID બનતું નથી.

## Automated regression coverage

- Desired schedule પહેલાં stale cancellation ન થાય.
- Schedule failure થાય ત્યારે જૂની pending notification જળવાય.
- Retry પર નવી notification schedule થાય અને પછી stale ID cancel થાય.
- Permission ન હોય ત્યારે profile-owned notifications cancel થાય.
- Profile isolation જળવાય.

## Run tests

```bash
flutter test test/features/finance/notifications
```

અથવા સંપૂર્ણ QA command:

```bash
bash tooling/run_notification_qa.sh
```

## મર્યાદાઓ

- Platform scheduler એ schedule request સ્વીકારી એ actual notification delivery ની ખાતરી નથી.
- OS reboot, battery optimization, app force-stop, permission revoke અને timezone changes માટે actual Android/iOS device પર test જરૂરી છે.
- આ milestone માં persistent retry queue ઉમેરવામાં આવી નથી. હાલ app resume, profile activation અને explicit refresh પર retry થાય છે.
- કોઈ scheduling error આવે તો caller સુધી error પહોંચે છે. UI માં user-facing error/retry message આ milestone નો ભાગ નથી.
- Flutter SDK ઉપલબ્ધ ન હોવાથી અહીં Dart/Flutter tests execute કરી શક્યા નથી. Python tooling tests અને source-level checks જ ચલાવી શકાય છે.
