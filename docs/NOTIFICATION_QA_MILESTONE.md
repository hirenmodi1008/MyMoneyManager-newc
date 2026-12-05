# Notification QA Milestone

આ milestone recurring reminder notification માટે repeatable QA command અને physical-device checklist ઉમેરે છે.

## Automated checks

Project root માંથી:

```bash
bash tooling/run_notification_qa.sh
```

આ ક્રમમાં notification planner, reconciliation, runtime, gateway source અને preferences tests ચલાવે છે, પછી `flutter analyze` ચલાવે છે.

APK ને device પર ફક્ત detect કરવા (install નહીં):

```bash
bash tooling/run_notification_qa.sh --apk build/app/outputs/flutter-apk/app-debug.apk
```

APK install/update અને launcher start કરવા:

```bash
bash tooling/run_notification_qa.sh --apk build/app/outputs/flutter-apk/app-debug.apk --install
```

એકથી વધુ devices જોડાયેલા હોય તો `--serial DEVICE_SERIAL` ઉમેરો. `--install` માટે `--apk` જરૂરી છે. Install step `adb install -r` વાપરે છે, uninstall અથવા app-data clear નથી કરતું.

## Physical-device test matrix

| Test | પ્રક્રિયા | Expected observation |
|---|---|---|
| Permission allow | Settings માં notification enable કરો, app માં permission request user action થી કરો | OS permission granted અને app notification enabled |
| Permission deny | Permission deny કરો અને refresh/reconcile ચલાવો | App pending managed notifications cancel કરે, crash ન થાય |
| Reminder scheduling | Active recurring rule ને future due date આપો, notification preference ON કરો | Due time પહેલાં પસંદ કરેલા lead interval પર notification schedule થાય |
| Preference OFF | Reminder notifications OFF કરો | આ profile ના managed reminder notifications cancel થાય |
| Profile switch | Profile A થી B પર switch કરો | A ના pending notifications cancel થાય; B ના rules પ્રમાણે schedule થાય |
| Lock/unlock | Profile deactivate/lock પછી ફરી unlock કરો | Locked profile data વાંચ્યા વગર notifications deactivate થાય; unlock પછી reconcile થાય |
| App resume | Rule અથવા preference update પછી app resume કરો | Active profile schedule reconcile થાય |
| Daily summary | Daily summary ON કરીને future local time સેટ કરો | એક daily summary schedule થાય |
| Device reboot | Reminder schedule થયા પછી ફોન restart કરો | Boot પછી scheduled reminder restore થાય |
| App update | App update પછી pending reminder તપાસો | Plugin boot receiver દ્વારા schedule restore થાય |
| Timezone/DST | Device timezone બદલો અને DST boundary નજીક schedule તપાસો | Actual delivery time platform પર verify કરો |
| No sensitive data | Notification preview/lock screen જુઓ | Amount, account name અથવા transaction detail દેખાવું નહીં |

## Physical-device test record

દરેક test માટે device model, Android version, app build number, test date/time, permission state, result (Pass/Fail/Not tested) અને failure logs નોંધો. Sensitive finance data અથવા screenshots શેર ન કરો.

## Scope અને limitations

- Automated Flutter tests અને static analysis code-level checks છે, OS delivery proof નથી.
- આ environment માં Flutter/Android SDK/ADB ઉપલબ્ધ નથી, તેથી અહીં actual Flutter tests, APK build અથવા phone delivery ચલાવી શક્યા નથી.
- Android exact alarm permission અથવા exact timing પર આધાર રાખતું નથી: adapter હાલમાં `inexactAllowWhileIdle` schedule mode વાપરે છે. Delivery time Android battery policy પ્રમાણે થોડું મોડું થઈ શકે છે.
- Force-stop પછી Android app ની scheduled work/boot behavior અલગ હોઈ શકે છે; device પર અલગથી verify કરવું.
- iOS notification delivery માટે અલગ iPhone/Xcode QA જરૂરી છે.
