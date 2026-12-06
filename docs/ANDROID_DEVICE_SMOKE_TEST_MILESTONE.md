# Android Device Smoke Test

આ helper built APK ને વાસ્તવિક Android device પર install/launch ચકાસવા માટે છે.

## પહેલાં

1. Android Debug APK build કરો:
   `flutter build apk --debug`
2. ફોનમાં Developer options અને USB debugging enable કરો.
3. USB દ્વારા ફોન જોડો અને authorization prompt મંજૂર કરો.
4. `adb devices` માં ફોન `device` તરીકે દેખાય તેની ખાતરી કરો.

## Dry run

Project root માંથી:

```bash
python3 tooling/android_device_smoke_test.py build/app/outputs/flutter-apk/app-debug.apk
```

આ ફક્ત connected device ચકાસે છે. APK install કે launch કરતું નથી.

## Actual install અને launch

```bash
python3 tooling/android_device_smoke_test.py build/app/outputs/flutter-apk/app-debug.apk --install
```

Multiple devices હોય તો `--serial DEVICE_SERIAL` ઉમેરો.

**સુરક્ષા:** આ script `adb install -r` વાપરે છે. તે app ને install/update કરે છે અને app data ને uninstall કરીને delete કરતું નથી. છતાં test પહેલાં મહત્વપૂર્ણ data નો backup રાખવો યોગ્ય છે. Script પોતે app data clear કે uninstall કરતી નથી.

## શું verify થાય છે?

- ADB માં એક selected/એકમાત્ર authorized device દેખાય છે.
- APK install/update command સફળ થાય છે.
- Launcher activity launch command સ્વીકારાય છે.
- Package manager app package નો installed path આપે છે.

આ smoke test app ની સંપૂર્ણ functionality, login, database migration, biometric unlock કે notification delivery સાબિત કરતું નથી. તે માટે device પર manual QA જરૂરી છે. ખાસ કરીને notification માટે permission મંજૂરી, app background/force-stop સ્થિતિ અને વાસ્તવિક scheduled delivery અલગથી તપાસવી પડશે.
