# Android/iOS Native Scaffold Generator Milestone

## Added
- `tooling/generate_native_scaffolding.py` generates fresh native templates using the locally installed Flutter CLI.
- Default mode is dry-run. `--apply` is required to change files.
- Generation happens in a temporary directory.
- Only missing files are copied. Existing Android/iOS native files are never overwritten.
- Generated Android namespace/applicationId and iOS PRODUCT_BUNDLE_IDENTIFIER are normalized to `com.hirenmodi1008.mymoneymanager`.
- Generated MainActivity is moved to the selected Kotlin package path and is not duplicated.
- Python tests cover safe copy, identity normalization, and MainActivity preservation.

## Run on a development machine
From the Flutter project root:

```bash
python3 tooling/generate_native_scaffolding.py
python3 tooling/generate_native_scaffolding.py --apply
python3 tooling/native_scaffold_audit.py
```

Then run `flutter pub get`, Android build on a machine with Android SDK, and iOS build on macOS with Xcode and CocoaPods.

## Limitations
- Flutter SDK is not installed in this build environment, so the generator could not be executed here.
- No Gradle wrapper JAR or Xcode project is fabricated or hand-written.
- This milestone is a safe local generation tool, not proof that native builds or device notifications work.
