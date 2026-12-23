import 'package:doodle_rooms/core/router/app_routes.dart';
import 'package:doodle_rooms/features/auth/domain/account.dart';
import 'package:doodle_rooms/features/auth/domain/auth_failure.dart';
import 'package:doodle_rooms/features/auth/domain/auth_validators.dart';
import 'package:doodle_rooms/features/auth/presentation/widgets/otp_code_field.dart';
import 'package:doodle_rooms/features/avatar/domain/avatar.dart';
import 'package:doodle_rooms/features/avatar/domain/avatar_preset.dart';
import 'package:doodle_rooms/features/avatar/presentation/avatar_view.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../../helpers/fake_auth_repository.dart';
import '../../helpers/pump_app.dart';

const _english = Locale('en');
const _googleNote = 'Your email and password are managed by Google.';

void main() {
  late FakeAuthRepository repository;

  setUp(() => repository = FakeAuthRepository.signedIn(displayName: 'Sara'));

  Account account({
    String? pendingEmail,
    bool hasPassword = true,
    DateTime? usernameChangedAt,
  }) => Account(
    email: 'sara@example.com',
    pendingEmail: pendingEmail,
    hasPassword: hasPassword,
    birthDate: DateTime(1998, 5, 20),
    usernameChangedAt: usernameChangedAt,
  );

  Future<ProviderContainer> open(
    WidgetTester tester, [
    String route = AppRoutes.account,
  ]) async {
    final container = await pumpApp(
      tester,
      repository: repository,
      locale: _english,
    );
    repository.accountCalls.clear();
    await goTo(tester, container, route);
    return container;
  }

  Future<void> tapText(WidgetTester tester, String text) async {
    await tester.ensureVisible(find.text(text));
    await tester.tap(find.text(text));
    await tester.pumpAndSettle();
  }

  FilledButton button(WidgetTester tester, String label) =>
      tester.widget(find.widgetWithText(FilledButton, label));

  group('being found by name', () {
    Finder setting() => find.byType(SwitchListTile);
    bool isOn(WidgetTester tester) =>
        tester.widget<SwitchListTile>(setting()).value;

    for (final (discoverable, on) in [
      (null, false),
      (false, false),
      (true, true),
    ]) {
      testWidgets('is ${on ? 'on' : 'off'} for $discoverable', (tester) async {
        repository = FakeAuthRepository.signedIn(discoverable: discoverable);
        await open(tester);
        expect(find.text('Show me in search'), findsOneWidget);
        expect(isOn(tester), on);
      });
    }

    testWidgets('is changed, and changed back', (tester) async {
      await open(tester);
      await tapText(tester, 'Show me in search');
      expect(isOn(tester), isTrue);
      expect(repository.profiles['user-1']!.discoverable, isTrue);
      await tapText(tester, 'Show me in search');
      expect(isOn(tester), isFalse);
      expect(repository.accountCalls, [
        'discoverable true',
        'discoverable false',
      ]);
    });

    testWidgets('stays as it is when saving fails', (tester) async {
      await open(tester);
      repository.accountFailure = AuthFailure.network;
      await tapText(tester, 'Show me in search');
      expect(isOn(tester), isFalse);
      expect(find.textContaining('No connection.'), findsOneWidget);
    });

    testWidgets('in Arabic', (tester) async {
      final container = await pumpApp(
        tester,
        repository: repository,
        locale: const Locale('ar'),
      );
      await goTo(tester, container, AppRoutes.account);
      expect(find.text('السماح بظهوري في البحث'), findsOneWidget);
    });
  });

  group('the account screen', () {
    testWidgets('opens from the profile', (tester) async {
      await repository.setAvatar(const Avatar.preset(AvatarPreset.moon));
      final container = await open(tester, AppRoutes.profile);
      expect(find.text('@sara'), findsOneWidget);
      expect(find.byType(AvatarPicture), findsOneWidget);

      await tapText(tester, 'Edit account');
      expect(currentLocation(container), AppRoutes.account);
    });

    testWidgets('with an email account, everything can be changed', (
      tester,
    ) async {
      await open(tester);
      expect(find.text('Sara'), findsOneWidget);
      expect(find.text('@sara'), findsOneWidget);
      expect(find.text('sara@example.com'), findsOneWidget);
      expect(find.text('Password'), findsOneWidget);
      expect(find.text(_googleNote), findsNothing);
      // Name, username, email and password; the date of birth is only shown.
      expect(find.byIcon(Icons.edit_rounded), findsNWidgets(4));
      expect(find.text('May 20, 1998'), findsOneWidget);
    });

    testWidgets('with Google, email and password are not ours', (tester) async {
      repository.account = account(hasPassword: false);
      await open(tester);
      expect(find.text(_googleNote), findsOneWidget);
      expect(find.text('sara@example.com'), findsNothing);
      expect(find.text('Password'), findsNothing);
      expect(find.byIcon(Icons.edit_rounded), findsNWidgets(2));
      expect(find.text('May 20, 1998'), findsOneWidget);
    });

    testWidgets('says when the username can be changed again', (tester) async {
      final changed = DateTime.now().subtract(const Duration(days: 3));
      repository.account = account(usernameChangedAt: changed);
      await open(tester);
      expect(find.textContaining('You can change it again on'), findsOneWidget);
    });

    testWidgets('shows an email that waits for confirmation', (tester) async {
      repository.account = account(pendingEmail: 'new@example.com');
      await open(tester);
      expect(find.textContaining('new@example.com'), findsOneWidget);
    });

    testWidgets('can load the details again', (tester) async {
      repository.fetchAccountFailure = AuthFailure.network;
      await open(tester);
      expect(find.text("Couldn't load your account details."), findsOneWidget);
      // The rest is there.
      expect(find.text('@sara'), findsOneWidget);

      repository.fetchAccountFailure = null;
      await tapText(tester, 'Try again');
      expect(find.text('sara@example.com'), findsOneWidget);
    });

    testWidgets('switches the language, also on the profile', (tester) async {
      await open(tester);
      await tapText(tester, 'العربية');
      expect(find.text('حسابك'), findsOneWidget);
      expect(repository.accountCalls, ['language ar']);
    });

    testWidgets('is closed to guests', (tester) async {
      await repository.signOut();
      final container = await open(tester);
      expect(currentLocation(container), isNot(AppRoutes.account));
    });
  });

  group('the display name', () {
    testWidgets('changes', (tester) async {
      await open(tester);
      await tapText(tester, 'Display name');
      await tester.enterText(find.byType(TextFormField), ' Sara B ');
      await tapText(tester, 'Save');
      expect(repository.profiles['user-1']!.displayName, 'Sara B');
      expect(find.text('Sara B'), findsOneWidget);
    });

    testWidgets('has the rules of the sign-up', (tester) async {
      await open(tester, AppRoutes.accountName);
      await tester.enterText(find.byType(TextFormField), '   ');
      await tapText(tester, 'Save');
      expect(repository.accountCalls, isEmpty);
    });
  });

  group('the username', () {
    testWidgets('changes, and then has to wait', (tester) async {
      await open(tester);
      await tapText(tester, 'Username');
      expect(button(tester, 'Save').onPressed, isNull);

      await tester.enterText(find.byType(TextFormField), 'Sara_2');
      await tester.pump(const Duration(seconds: 1));
      await tapText(tester, 'Save');
      expect(repository.accountCalls, ['username sara_2']);
      expect(find.text('@sara_2'), findsOneWidget);
      expect(find.textContaining('You can change it again on'), findsOneWidget);
    });

    testWidgets('is locked during the cooldown', (tester) async {
      final changed = DateTime.now().subtract(const Duration(days: 29));
      repository.account = account(usernameChangedAt: changed);
      await open(tester, AppRoutes.accountUsername);
      expect(
        tester.widget<TextFormField>(find.byType(TextFormField)).enabled,
        isFalse,
      );
      expect(button(tester, 'Save').onPressed, isNull);
      final next = changed.add(kUsernameCooldown);
      final date = MaterialLocalizations.of(
        tester.element(find.byType(TextFormField)),
      ).formatShortDate(next);
      expect(find.text('You can change it again on $date.'), findsOneWidget);
    });

    testWidgets('is free again after 30 days', (tester) async {
      repository.account = account(
        usernameChangedAt: DateTime.now().subtract(kUsernameCooldown),
      );
      await open(tester, AppRoutes.accountUsername);
      expect(
        tester.widget<TextFormField>(find.byType(TextFormField)).enabled,
        isTrue,
      );
    });

    testWidgets('may not be taken', (tester) async {
      await open(tester, AppRoutes.accountUsername);
      await tester.enterText(find.byType(TextFormField), 'taken_name');
      await tapText(tester, 'Save');
      expect(repository.accountCalls, isEmpty);
      expect(find.byType(TextFormField), findsOneWidget);
      expect(repository.profiles['user-1']!.username, 'sara');
    });

    testWidgets('shows a cooldown that started on another device', (
      tester,
    ) async {
      await open(tester, AppRoutes.accountUsername);
      repository
        ..accountFailure = AuthFailure.usernameCooldown
        ..account = account(usernameChangedAt: DateTime.now());
      await tester.enterText(find.byType(TextFormField), 'sara_2');
      await tester.pump(const Duration(seconds: 1));
      await tapText(tester, 'Save');
      expect(find.textContaining('You can change it again on'), findsOneWidget);
      expect(button(tester, 'Save').onPressed, isNull);
    });
  });

  group('the email', () {
    Finder codeOf(String address) => find.descendant(
      of: find.byKey(ValueKey('code-$address')),
      matching: find.byType(OtpCodeField),
    );

    testWidgets('changes after both codes', (tester) async {
      final container = await open(tester, AppRoutes.accountEmail);
      expect(find.textContaining('current email and another'), findsOneWidget);
      await tester.enterText(find.byType(TextFormField), 'new@example.com');
      await tapText(tester, 'Send codes');
      expect(repository.accountCalls, ['email new@example.com']);
      expect(find.text('new@example.com'), findsOneWidget);

      await tester.enterText(codeOf('new@example.com'), '123456');
      await tester.pumpAndSettle();
      expect(find.text('Confirmed'), findsOneWidget);
      expect(codeOf('new@example.com'), findsNothing);
      expect(repository.account.email, 'sara@example.com');

      await tester.enterText(codeOf('sara@example.com'), '123456');
      await tester.pumpAndSettle();
      expect(repository.account.email, 'new@example.com');
      expect(currentLocation(container), AppRoutes.account);
      expect(find.text('new@example.com'), findsOneWidget);
    });

    testWidgets('comes back to the address that is waiting', (tester) async {
      repository.account = account(pendingEmail: 'new@example.com');
      await open(tester, AppRoutes.accountEmail);
      expect(find.byType(OtpCodeField), findsNWidgets(2));
      expect(find.text('new@example.com'), findsOneWidget);

      await tapText(tester, 'Use a different new email');
      expect(find.byType(OtpCodeField), findsNothing);
      expect(find.text('Send codes'), findsOneWidget);
    });

    testWidgets('a wrong code changes nothing', (tester) async {
      repository.account = account(pendingEmail: 'new@example.com');
      await open(tester, AppRoutes.accountEmail);
      await tester.enterText(codeOf('sara@example.com'), '000000');
      await tester.pumpAndSettle();
      expect(find.text('Confirmed'), findsNothing);
      expect(find.byIcon(Icons.error_outline_rounded), findsOneWidget);
      expect(repository.account.email, 'sara@example.com');
    });

    testWidgets('new codes void what was confirmed', (tester) async {
      await open(tester, AppRoutes.accountEmail);
      await tester.enterText(find.byType(TextFormField), 'new@example.com');
      await tapText(tester, 'Send codes');
      await tester.enterText(codeOf('new@example.com'), '123456');
      await tester.pumpAndSettle();
      expect(find.text('Confirmed'), findsOneWidget);

      await tester.pump(const Duration(seconds: 61));
      await tapText(tester, 'Resend code');
      expect(repository.accountCalls.last, 'resend sara@example.com');
      expect(find.text('Confirmed'), findsNothing);
      expect(find.byType(OtpCodeField), findsNWidgets(2));
    });

    testWidgets('must be another one, and free', (tester) async {
      await open(tester, AppRoutes.accountEmail);
      await tester.enterText(find.byType(TextFormField), ' SARA@example.com');
      await tapText(tester, 'Send codes');
      expect(find.text('This is already your email.'), findsOneWidget);
      expect(repository.accountCalls, isEmpty);

      repository.accountFailure = AuthFailure.emailAlreadyRegistered;
      await tester.enterText(find.byType(TextFormField), 'omar@example.com');
      await tapText(tester, 'Send codes');
      expect(find.text('This email is already in use.'), findsOneWidget);
    });

    testWidgets('of a Google account cannot be changed', (tester) async {
      repository.account = account(hasPassword: false);
      await open(tester, AppRoutes.accountEmail);
      expect(find.text(_googleNote), findsOneWidget);
      expect(find.byType(TextFormField), findsNothing);
    });
  });

  group('the password', () {
    Future<void> fill(
      WidgetTester tester, {
      required String current,
      String next = 'new-password-1',
      String? confirm,
    }) async {
      for (final (key, text) in [
        ('current-password', current),
        ('new-password', next),
        ('confirm-password', confirm ?? next),
      ]) {
        await tester.enterText(find.byKey(ValueKey(key)), text);
      }
      final save = find.byType(FilledButton);
      await tester.ensureVisible(save);
      await tester.tap(save);
      await tester.pumpAndSettle();
    }

    testWidgets('changes with the current one', (tester) async {
      final container = await open(tester, AppRoutes.accountPassword);
      await fill(tester, current: FakeAuthRepository.password);
      expect(repository.accountCalls, ['password new-password-1']);
      expect(currentLocation(container), AppRoutes.account);
    });

    testWidgets('does not change with a wrong one', (tester) async {
      await open(tester, AppRoutes.accountPassword);
      await fill(tester, current: 'guess');
      expect(find.text('Your current password is incorrect.'), findsOneWidget);
      expect(repository.accountCalls, isEmpty);
    });

    testWidgets('has the rules of the sign-up', (tester) async {
      await open(tester, AppRoutes.accountPassword);
      await fill(tester, current: FakeAuthRepository.password, next: 'short');
      expect(repository.accountCalls, isEmpty);
      await fill(
        tester,
        current: FakeAuthRepository.password,
        confirm: 'something-else',
      );
      expect(repository.accountCalls, isEmpty);
    });

    testWidgets('of a Google account cannot be changed', (tester) async {
      repository.account = account(hasPassword: false);
      await open(tester, AppRoutes.accountPassword);
      expect(find.text(_googleNote), findsOneWidget);
      expect(find.byType(TextFormField), findsNothing);
    });
  });
}
