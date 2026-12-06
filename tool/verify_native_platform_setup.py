from pathlib import Path
import xml.etree.ElementTree as ET

root = Path(__file__).resolve().parents[1]
checks = []

def check(name, condition):
    checks.append((name, bool(condition)))

manifest = root / 'android/app/src/main/AndroidManifest.xml'
app_gradle = root / 'android/app/build.gradle.kts'
main_activity = root / 'android/app/src/main/kotlin/com/hirenmodi1008/mymoneymanager/MainActivity.kt'
app_delegate = root / 'ios/Runner/AppDelegate.swift'
plist = root / 'ios/Runner/Info.plist'
gateway = root / 'lib/features/finance/notifications/flutter_local_notifications_gateway.dart'

manifest_text = manifest.read_text()
gradle_text = app_gradle.read_text()
gateway_text = gateway.read_text()
check('Android manifest exists', manifest.is_file())
check('Android package identity set', 'com.hirenmodi1008.mymoneymanager' in gradle_text)
check('Kotlin MainActivity package matches', 'package com.hirenmodi1008.mymoneymanager' in main_activity.read_text())
check('Android compile SDK 35', 'compileSdk = 35' in gradle_text)
check('Android core library desugaring enabled', 'isCoreLibraryDesugaringEnabled = true' in gradle_text)
check('POST_NOTIFICATIONS permission', 'android.permission.POST_NOTIFICATIONS' in manifest_text)
check('Boot restore permission and receiver', 'android.permission.RECEIVE_BOOT_COMPLETED' in manifest_text and 'ScheduledNotificationBootReceiver' in manifest_text)
check('Scheduled notification receiver', 'ScheduledNotificationReceiver' in manifest_text)
check('No exact-alarm permission requested', 'SCHEDULE_EXACT_ALARM' not in manifest_text and 'USE_EXACT_ALARM' not in manifest_text)
check('iOS AppDelegate notification delegate', 'UNUserNotificationCenter.current().delegate = self' in app_delegate.read_text())
check('iOS Info.plist exists', plist.is_file())
check('Timezone database initialized before scheduling', 'tz_data.initializeTimeZones();' in gateway_text)
check('Notification uses dedicated small icon', "@drawable/ic_stat_notification" in gateway_text)

for xml_path in [manifest, root/'android/app/src/main/res/drawable/ic_stat_notification.xml', root/'android/app/src/main/res/drawable/ic_launcher.xml', plist]:
    ET.parse(xml_path)
check('Android manifest and vector/plist XML parse', True)

for name, passed in checks:
    print(f"{'PASS' if passed else 'FAIL'}: {name}")
print(f"RESULT: {sum(p for _, p in checks)}/{len(checks)} checks passed")
if not all(p for _, p in checks):
    raise SystemExit(1)
