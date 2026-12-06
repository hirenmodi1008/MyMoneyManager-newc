# Local Flutter Development Bootstrap

આ project માં Android/iOS native files બનાવવા અને dependencies મેળવવા માટેનો safe helper છે. આ script Flutter SDK install કરતું નથી, Android SDK download કરતું નથી અને Android licenses સ્વીકારતું નથી.

## 1. પહેલાં જરૂરી software install કરો

- Flutter stable SDK install કરો: https://docs.flutter.dev/get-started/install
- Android Studio install કરો: https://developer.android.com/studio
- Android Studio માં Android SDK Platform 35, Android SDK Build-Tools, Android SDK Platform-Tools અને Android SDK Command-line Tools install કરો.
- Flutter અને Android SDK ના paths તમારા operating system ના PATH / `ANDROID_SDK_ROOT` માં configure કરો.
- Terminal ફરી ખોલીને `flutter doctor -v` ચલાવો.
- Android licenses માટે `flutter doctor --android-licenses` ચલાવીને prompts જાતે review કરીને accept કરો.

## 2. Project bootstrap

Project root માંથી પહેલાં dry-run:

```bash
python3 tooling/bootstrap_development_project.py
```

આ ફક્ત commands બતાવે છે. કોઈ file generate થતી નથી અને કોઈ dependency download થતી નથી.

Commands review કર્યા પછી:

```bash
python3 tooling/bootstrap_development_project.py --apply
```

આ ક્રમમાં:
1. `flutter create` દ્વારા Android/iOS native templates generate કરીને ફક્ત missing files merge કરે છે.
2. Existing files overwrite કર્યા વગર `flutter pub get` ચલાવે છે.

## 3. Debug APK build

જ્યારે ઉપરનું bootstrap સફળ થાય અને Android SDK યોગ્ય રીતે configure હોય:

```bash
python3 tooling/bootstrap_development_project.py --apply --build
```

આ વધારામાં `flutter build apk --debug` ચલાવે છે. Build failure થાય તો આગળના commands ચલાવવાનું બંધ કરે છે.

## 4. Validation

```bash
bash tooling/run_android_validation.sh
```

આ preflight, Flutter doctor, dependency resolution, analyze, tests અને debug APK build ચલાવે છે.

## 5. iOS

iOS build માટે macOS, Xcode અને CocoaPods જરૂરી છે. Flutter native scaffold generate કરી શકે છે, પરંતુ iOS build આ Linux/Windows setup પરથી validate કરી શકાતો નથી. macOS પર `flutter doctor -v`, `cd ios && pod install`, પછી `flutter build ios --no-codesign` ચલાવો.

## મહત્વની મર્યાદા

આ helper local developer machine પર commands ચલાવવાની તૈયારી કરે છે. આ ZIP માંથી APK build થઈ ગયો છે એવો અર્થ નથી. Actual build, emulator/phone installation, notification permission અને scheduled notification test તમારા configured Android environment પર જ verify કરવા પડશે.
