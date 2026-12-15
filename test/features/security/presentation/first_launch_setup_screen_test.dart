import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:cryptography/cryptography.dart';
import 'package:go_router/go_router.dart';
import 'package:my_money_manager/core/security/app_session_manager.dart';
import 'package:my_money_manager/core/security/biometric_auth_service.dart';
import 'package:my_money_manager/core/security/master_credential_service.dart';
import 'package:my_money_manager/core/security/master_credential_store.dart';
import 'package:my_money_manager/features/security/presentation/app_session_gate.dart';
import 'package:my_money_manager/features/security/presentation/app_lock_screen.dart';
import 'package:my_money_manager/features/security/presentation/first_launch_setup_screen.dart';

class _MemoryCredentialStore implements MasterCredentialStore {
  String? record;

  @override
  Future<void> deleteRecord() async {
    record = null;
  }

  @override
  Future<String?> readRecord() async => record;

  @override
  Future<void> writeRecord(String value) async {
    record = value;
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late _MemoryCredentialStore store;
  late MasterCredentialService credentials;
  late AppSessionManager session;
  late GoRouter router;
  var credentialConfigured = false;

  setUp(() {
    store = _MemoryCredentialStore();
    credentialConfigured = false;
    // Keep widget tests fast. The injected derivation is used consistently
    // for both verifier creation and verification; production retains the
    // service's 310,000-iteration default.
    credentials = MasterCredentialService(
      store: store,
      derivation: Pbkdf2(
        macAlgorithm: Hmac.sha256(),
        iterations: 1000,
        bits: 256,
      ),
    );
    session = AppSessionManager(
      credentials: credentials,
      biometrics: BiometricAuthService(),
      // This widget test verifies credential creation and unlock, not idle
      // locking. Disable the production inactivity timer to avoid leaving a
      // two-minute timer pending in Flutter's fake-async test zone.
      inactivityTimeout: Duration.zero,
      lockOnBackground: false,
    );
    router = GoRouter(
      initialLocation: '/welcome',
      routes: [
        GoRoute(
          path: '/welcome',
          builder: (context, state) => FirstLaunchSetupScreen(
            credentials: credentials,
            session: session,
            onCredentialConfigured: () {
              credentialConfigured = true;
            },
          ),
        ),
        GoRoute(
          path: '/profiles',
          builder: (context, state) =>
              const Scaffold(body: Text('First profile setup')),
        ),
      ],
    );
  });

  tearDown(() {
    router.dispose();
    session.dispose();
  });

  testWidgets(
    'fresh install gate shows welcome setup instead of app lock',
    (tester) async {
      await tester.pumpWidget(
        MaterialApp(
          home: AppSessionGate(
            credentials: credentials,
            session: session,
            hasExistingProfileRegistry: () async => false,
            onUnlocked: () {},
            child: const Scaffold(body: Text('Dashboard')),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Welcome to My Money Manager'), findsOneWidget);
      expect(
        find.text('Unlock to open your financial workspace.'),
        findsNothing,
      );
    },
  );

  testWidgets(
    'configured installation keeps the existing lock screen',
    (tester) async {
      await credentials.setMasterPassword('Existing-passphrase-2026');

      await tester.pumpWidget(
        MaterialApp(
          home: AppSessionGate(
            credentials: credentials,
            session: session,
            hasExistingProfileRegistry: () async => false,
            onUnlocked: () {},
            child: const Scaffold(body: Text('Dashboard')),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(
        find.text('Unlock to open your financial workspace.'),
        findsOneWidget,
      );
      expect(find.text('Welcome to My Money Manager'), findsNothing);
    },
  );

  testWidgets(
    'missing credential with existing encrypted registry requires recovery',
    (tester) async {
      await tester.pumpWidget(
        MaterialApp(
          home: AppSessionGate(
            credentials: credentials,
            session: session,
            hasExistingProfileRegistry: () async => true,
            onUnlocked: () {},
            child: const Scaffold(body: Text('Dashboard')),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(
        find.text('Existing financial data needs recovery'),
        findsOneWidget,
      );
      expect(find.text('Welcome to My Money Manager'), findsNothing);
      expect(find.text('Create master password'), findsNothing);
      expect(await credentials.isConfigured, isFalse);
    },
  );

  testWidgets('first launch exposes editable password fields', (tester) async {
    await tester.pumpWidget(MaterialApp.router(routerConfig: router));

    expect(find.text('Welcome to My Money Manager'), findsOneWidget);
    expect(
      find.byKey(const ValueKey('first-launch-master-password')),
      findsOneWidget,
    );
    expect(
      find.byKey(const ValueKey('first-launch-confirm-password')),
      findsOneWidget,
    );

    await tester.enterText(
      find.byKey(const ValueKey('first-launch-master-password')),
      'First-passphrase-2026',
    );
    await tester.enterText(
      find.byKey(const ValueKey('first-launch-confirm-password')),
      'First-passphrase-2026',
    );
    await tester.pump();

    final button = tester.widget<FilledButton>(
      find.widgetWithText(FilledButton, 'Create master password'),
    );
    expect(button.onPressed, isNotNull);
  });

  testWidgets(
    'master password CTA stays disabled below minimum length',
    (tester) async {
      await tester.pumpWidget(MaterialApp.router(routerConfig: router));
      final passwordField =
          find.byKey(const ValueKey('first-launch-master-password'));
      final confirmationField =
          find.byKey(const ValueKey('first-launch-confirm-password'));

      await tester.enterText(passwordField, 'short');
      await tester.enterText(confirmationField, 'short');
      await tester.pump();

      var button = tester.widget<FilledButton>(
        find.widgetWithText(FilledButton, 'Create master password'),
      );
      expect(button.onPressed, isNull);

      await tester.enterText(passwordField, 'Long-enough-pass-2026');
      await tester.enterText(confirmationField, 'Long-enough-pass-2026');
      await tester.pump();

      button = tester.widget<FilledButton>(
        find.widgetWithText(FilledButton, 'Create master password'),
      );
      expect(button.onPressed, isNotNull);
    },
  );

  testWidgets(
    'master password field accepts backspace editing',
    (tester) async {
      await tester.pumpWidget(MaterialApp.router(routerConfig: router));
      final passwordField =
          find.byKey(const ValueKey('first-launch-master-password'));

      await tester.enterText(passwordField, 'First-passphrase-2026');
      await tester.tap(passwordField);
      tester.testTextInput.updateEditingValue(
        TextEditingValue(
          text: 'First-passphrase-202',
          selection: TextSelection.collapsed(
            offset: 'First-passphrase-202'.length,
          ),
        ),
      );
      await tester.pump();

      final editable = tester.widget<EditableText>(
        find.descendant(
          of: passwordField,
          matching: find.byType(EditableText),
        ),
      );
      expect(editable.controller.text, 'First-passphrase-202');
    },
  );

  testWidgets(
    'erased password can be replaced without stale characters',
    (tester) async {
      await tester.pumpWidget(MaterialApp.router(routerConfig: router));
      final passwordField =
          find.byKey(const ValueKey('first-launch-master-password'));

      await tester.enterText(passwordField, 'Old-password-123');
      await tester.tap(passwordField);
      tester.testTextInput.updateEditingValue(
        TextEditingValue(
          text: 'Old-password-12',
          selection: TextSelection.collapsed(offset: 'Old-password-12'.length),
        ),
      );
      await tester.pump();
      tester.testTextInput.updateEditingValue(
        TextEditingValue(
          text: 'New-password-456',
          selection: TextSelection.collapsed(offset: 'New-password-456'.length),
        ),
      );
      await tester.pump();

      final editable = tester.widget<EditableText>(
        find.descendant(
          of: passwordField,
          matching: find.byType(EditableText),
        ),
      );
      expect(editable.controller.text, 'New-password-456');
      expect(find.text('16 characters'), findsOneWidget);
      expect(find.text('15 characters'), findsNothing);
    },
  );

  testWidgets(
    'mismatched passwords keep credential creation disabled',
    (tester) async {
      await tester.pumpWidget(MaterialApp.router(routerConfig: router));
      await tester.enterText(
        find.byKey(const ValueKey('first-launch-master-password')),
        'First-passphrase-2026',
      );
      await tester.enterText(
        find.byKey(const ValueKey('first-launch-confirm-password')),
        'Different-passphrase-2026',
      );
      await tester.pump();
      final button = tester.widget<FilledButton>(
        find.widgetWithText(FilledButton, 'Create master password'),
      );
      expect(button.onPressed, isNull);
      expect(await credentials.isConfigured, isFalse);
      expect(session.isLocked, isTrue);
    },
  );

  testWidgets(
    'creates credential, unlocks session and continues to profiles',
    (tester) async {
      await tester.pumpWidget(MaterialApp.router(routerConfig: router));
      await tester.enterText(
        find.byKey(const ValueKey('first-launch-master-password')),
        'First-passphrase-2026',
      );
      await tester.enterText(
        find.byKey(const ValueKey('first-launch-confirm-password')),
        'First-passphrase-2026',
      );
      await tester.pump();

      final createButton = find.text('Create master password');
      await tester.ensureVisible(createButton);
      await tester.pump();
      final createButtonWidget = tester.widget<FilledButton>(
        find.widgetWithText(FilledButton, 'Create master password'),
      );
      expect(
        createButtonWidget.onPressed,
        isNotNull,
        reason: 'Matching valid passwords must enable credential creation.',
      );

      await tester.tap(createButton);
      await tester.pump();
      await tester.runAsync(() async {
        final deadline = DateTime.now().add(const Duration(seconds: 10));
        while (session.isLocked && DateTime.now().isBefore(deadline)) {
          await Future<void>.delayed(const Duration(milliseconds: 10));
        }
      });
      await tester.pumpAndSettle();

      expect(
        store.record,
        isNotNull,
        reason: 'The create-password action must persist a verifier record.',
      );
      expect(await credentials.isConfigured, isTrue);
      expect(await credentials.verify('First-passphrase-2026'), isTrue);
      expect(session.isLocked, isFalse);
      expect(credentialConfigured, isTrue);
      expect(find.text('First profile setup'), findsOneWidget);
    },
  );

  testWidgets(
    'successful app unlock navigates to profiles for explicit database reopen',
    (tester) async {
      await credentials.setMasterPassword('Existing-passphrase-2026');
      router.dispose();
      router = GoRouter(
        initialLocation: '/dashboard',
        routes: [
          GoRoute(
            path: '/dashboard',
            builder: (context, state) =>
                const Scaffold(body: Text('Dashboard')),
          ),
          GoRoute(
            path: '/profiles',
            builder: (context, state) =>
                const Scaffold(body: Text('Choose profile to reopen')),
          ),
        ],
      );

      await tester.pumpWidget(
        MaterialApp.router(
          routerConfig: router,
          builder: (context, child) => AppSessionGate(
            credentials: credentials,
            session: session,
            hasExistingProfileRegistry: () async => true,
            onUnlocked: () => router.go('/profiles'),
            child: child ?? const SizedBox.shrink(),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(
        find.text('Unlock to open your financial workspace.'),
        findsOneWidget,
      );
      await tester.tap(find.text('Use master password'));
      await tester.pumpAndSettle();
      final passwordField =
          find.byKey(const ValueKey('app-lock-master-password'));
      await tester.enterText(passwordField, 'Incorrect-passphrase-2026');
      await tester.pump();
      await tester.tap(find.text('Unlock'));
      await tester.pumpAndSettle();

      expect(session.isLocked, isTrue);
      expect(
        find.text('Incorrect master password. Please try again.'),
        findsOneWidget,
      );
      expect(find.text('Choose profile to reopen'), findsNothing);

      await tester.enterText(passwordField, 'Existing-passphrase-2026');
      await tester.pump();
      await tester.tap(find.text('Unlock'));
      await tester.pumpAndSettle();

      expect(session.isLocked, isFalse);
      expect(find.text('Choose profile to reopen'), findsOneWidget);
    },
  );

  testWidgets(
    'existing-install password field handles backspace then replacement on relaunch',
    (tester) async {
      await credentials.setMasterPassword('Existing-passphrase-2026');
      await tester.pumpWidget(
        MaterialApp(
          home: AppSessionGate(
            credentials: credentials,
            session: session,
            hasExistingProfileRegistry: () async => true,
            onUnlocked: () {},
            child: const Scaffold(body: Text('Financial workspace')),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Unlock to open your financial workspace.'), findsOneWidget);
      await tester.tap(find.text('Use master password'));
      await tester.pumpAndSettle();

      final passwordField =
          find.byKey(const ValueKey('app-lock-master-password'));
      await tester.enterText(passwordField, 'Old-password-123');
      await tester.tap(passwordField);
      final focusedEditable = tester.widget<EditableText>(
        find.descendant(
          of: passwordField,
          matching: find.byType(EditableText),
        ),
      );
      focusedEditable.controller.selection = TextSelection.collapsed(
        offset: focusedEditable.controller.text.length,
      );
      await tester.sendKeyEvent(LogicalKeyboardKey.backspace);
      await tester.pump();

      var editable = tester.widget<EditableText>(
        find.descendant(
          of: passwordField,
          matching: find.byType(EditableText),
        ),
      );
      expect(editable.controller.text, 'Old-password-12');

      // Model the soft-keyboard IME delivering a deletion edit, separately
      // from the hardware Backspace key event above.
      tester.testTextInput.updateEditingValue(
        const TextEditingValue(
          text: 'Old-password-1',
          selection: TextSelection.collapsed(offset: 14),
        ),
      );
      await tester.pump();
      editable = tester.widget<EditableText>(
        find.descendant(
          of: passwordField,
          matching: find.byType(EditableText),
        ),
      );
      expect(editable.controller.text, 'Old-password-1');

      await tester.enterText(passwordField, 'New-password-456');
      await tester.pump();
      editable = tester.widget<EditableText>(
        find.descendant(
          of: passwordField,
          matching: find.byType(EditableText),
        ),
      );
      expect(editable.controller.text, 'New-password-456');

      await tester.tap(find.byIcon(Icons.visibility_outlined));
      await tester.pump();
      editable = tester.widget<EditableText>(
        find.descendant(
          of: passwordField,
          matching: find.byType(EditableText),
        ),
      );
      expect(editable.controller.text, 'New-password-456');
      expect(find.text('Financial workspace'), findsNothing);
    },
  );

  testWidgets(
    'existing-install password field preserves exact erase and retype input',
    (tester) async {
      await credentials.setMasterPassword('Existing-passphrase-2026');
      await tester.pumpWidget(
        MaterialApp(home: AppLockScreen(session: session, onUnlocked: () {})),
      );
      await tester.tap(find.text('Use master password'));
      await tester.pumpAndSettle();

      final passwordField =
          find.byKey(const ValueKey('app-lock-master-password'));
      expect(passwordField, findsOneWidget);
      expect(
        tester.widget<TextField>(passwordField).keyboardType,
        TextInputType.visiblePassword,
      );

      await tester.enterText(passwordField, 'Old-password-123');
      tester.testTextInput.updateEditingValue(
        TextEditingValue(
          text: 'Old-password-12',
          selection: TextSelection.collapsed(offset: 'Old-password-12'.length),
        ),
      );
      await tester.pump();
      tester.testTextInput.updateEditingValue(
        TextEditingValue(
          text: 'New-password-456',
          selection: TextSelection.collapsed(offset: 'New-password-456'.length),
        ),
      );
      await tester.pump();

      var editable = tester.widget<EditableText>(
        find.descendant(
          of: passwordField,
          matching: find.byType(EditableText),
        ),
      );
      expect(editable.controller.text, 'New-password-456');

      await tester.tap(find.byIcon(Icons.visibility_outlined));
      await tester.pump();
      editable = tester.widget<EditableText>(
        find.descendant(
          of: passwordField,
          matching: find.byType(EditableText),
        ),
      );
      expect(editable.controller.text, 'New-password-456');
    },
  );
}
