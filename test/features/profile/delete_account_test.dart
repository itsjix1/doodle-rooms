import 'dart:async';
import 'dart:typed_data';

import 'package:doodle_rooms/core/localization/locale_provider.dart';
import 'package:doodle_rooms/core/router/app_routes.dart';
import 'package:doodle_rooms/features/auth/application/auth_providers.dart';
import 'package:doodle_rooms/features/auth/domain/auth_failure.dart';
import 'package:doodle_rooms/features/auth/presentation/widgets/form_error_banner.dart';
import 'package:doodle_rooms/features/canvas/data/draft_store.dart';
import 'package:doodle_rooms/features/canvas/domain/stroke.dart';
import 'package:doodle_rooms/features/profile/application/account_deletion.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../../helpers/fake_auth_repository.dart';
import '../../helpers/fake_community.dart';
import '../../helpers/fake_ideas.dart';
import '../../helpers/fake_scrapbook.dart';
import '../../helpers/fake_strokes_repository.dart';
import '../../helpers/memory_room_tips_store.dart';
import '../../helpers/pump_app.dart';

final _stroke = Stroke(
  id: 's1',
  tool: StrokeTool.pen,
  color: const Color(0xFFF07C9B),
  width: 8,
  points: [1, 1, 2, 2],
);

void main() {
  late FakeAuthRepository auth;
  late MemoryDraftStore drafts;
  late MemoryRoomTipsStore tips;
  late MemoryDismissedIdeaStore ideas;
  late FakeScrapbook scrapbook;
  late MemoryMediaCache media;
  late FakeCommunity community;

  final myDraft = draftKey(userId: 'user-1', boardId: 'b1');
  final otherDraft = draftKey(userId: 'user-2', boardId: 'b1');

  setUp(() {
    auth = FakeAuthRepository.signedIn();
    drafts = MemoryDraftStore()
      ..drafts[myDraft] = [_stroke]
      ..drafts[otherDraft] = [_stroke];
    tips = MemoryRoomTipsStore()
      ..seen.addAll(['user-1', 'user-2'])
      ..seenChallenge.addAll(['user-1', 'user-2']);
    ideas = MemoryDismissedIdeaStore()
      ..days.addAll({'user-1': '2026-12-22', 'user-2': '2026-12-22'});
    scrapbook = FakeScrapbook();
    media = scrapbook.cache..files['b1/photo.jpg'] = Uint8List(1);
    community = FakeCommunity()..cache.files['posts/p1.png'] = Uint8List(1);
  });

  void expectDeviceCleaned() {
    expect(drafts.drafts.keys, [otherDraft]);
    expect(tips.seen, {'user-2'});
    expect(tips.seenChallenge, {'user-2'});
    expect(ideas.days.keys, ['user-2']);
    expect(media.files, isEmpty);
    expect(community.cache.files, isEmpty);
  }

  void expectDeviceUntouched() {
    expect(drafts.drafts.keys, [myDraft, otherDraft]);
    expect(tips.seen, {'user-1', 'user-2'});
    expect(ideas.days.keys, ['user-1', 'user-2']);
    expect(media.files, hasLength(1));
    expect(community.cache.files, hasLength(1));
  }

  group('AccountDeletion', () {
    AccountDeletion deletion() => AccountDeletion(
      auth: auth,
      drafts: drafts,
      tips: tips,
      ideas: ideas,
      media: media,
      thumbnails: community.cache,
    );

    Matcher failsWith(AuthFailure failure) => throwsA(
      isA<AuthFailureException>().having((e) => e.failure, 'failure', failure),
    );

    test(
      'deletes, signs out and cleans only this user from the device',
      () async {
        await deletion().deleteAccount();

        expect(auth.deletedUserIds, {'user-1'});
        expect(auth.signOutCalls, 1);
        expect(auth.currentUserId, isNull);
        expectDeviceCleaned();
      },
    );

    test('a failure leaves the session and the device alone', () async {
      for (final failure in [
        AuthFailure.network,
        AuthFailure.tooManyRequests,
        AuthFailure.unknown,
      ]) {
        auth.deleteMyAccountFailures.add(failure);
        await expectLater(deletion().deleteAccount(), failsWith(failure));
      }

      expect(auth.signOutCalls, 0);
      expect(auth.currentUserId, 'user-1');
      expectDeviceUntouched();
    });

    test('an account that is already gone counts as deleted', () async {
      auth.deleteMyAccountFailures.add(AuthFailure.notSignedIn);

      await deletion().deleteAccount();

      expect(auth.currentUserId, isNull);
      expectDeviceCleaned();
    });

    test('a failing sign-out does not stop the clean-up', () async {
      auth.signOutFailure = AuthFailure.network;

      await deletion().deleteAccount();

      expectDeviceCleaned();
    });

    test('refuses without a session', () async {
      auth = FakeAuthRepository();

      await expectLater(
        deletion().deleteAccount(),
        failsWith(AuthFailure.notSignedIn),
      );
      expect(auth.deleteMyAccountCalls, 0);
    });
  });

  group('profile screen', () {
    Future<ProviderContainer> openProfile(
      WidgetTester tester, {
      Locale locale = AppLocales.english,
    }) async {
      final container = await pumpApp(
        tester,
        repository: auth,
        drafts: drafts,
        tips: tips,
        dismissedIdeas: ideas,
        scrapbook: scrapbook,
        community: community,
        locale: locale,
      );
      await goTo(tester, container, AppRoutes.profile);
      return container;
    }

    Finder deleteButton() =>
        find.widgetWithText(FilledButton, 'Delete my account');

    bool canDelete(WidgetTester tester) =>
        tester.widget<FilledButton>(deleteButton()).onPressed != null;

    Future<void> openConfirm(WidgetTester tester) async {
      await tester.ensureVisible(find.text('Delete account'));
      await tester.tap(find.text('Delete account'));
      await tester.pumpAndSettle();
      await tester.tap(find.widgetWithText(FilledButton, 'Continue'));
      await tester.pumpAndSettle();
    }

    testWidgets('explains, asks for the username, then ends as a guest at '
        'home', (tester) async {
      final container = await openProfile(tester);

      await tester.ensureVisible(find.text('Delete account'));
      await tester.tap(find.text('Delete account'));
      await tester.pumpAndSettle();
      expect(find.text('What gets deleted'), findsOneWidget);
      expect(find.text('What stays'), findsOneWidget);

      await tester.tap(find.widgetWithText(FilledButton, 'Continue'));
      await tester.pumpAndSettle();
      expect(find.text('sara'), findsOneWidget);
      expect(canDelete(tester), isFalse);

      await tester.enterText(find.byType(TextField), 'sar');
      await tester.pump();
      expect(canDelete(tester), isFalse);
      // Enter does not get around the disabled button.
      await tester.testTextInput.receiveAction(TextInputAction.done);
      await tester.pumpAndSettle();
      expect(auth.deleteMyAccountCalls, 0);

      // Case and surrounding spaces do not matter, like at sign-up.
      await tester.enterText(find.byType(TextField), ' Sara ');
      await tester.pump();
      await tester.tap(deleteButton());
      await tester.pumpAndSettle();

      expect(auth.deletedUserIds, {'user-1'});
      expect(currentLocation(container), AppRoutes.home);
      expect(container.read(isSignedInProvider), isFalse);
      expect(find.byType(AlertDialog), findsNothing);
      expect(
        find.descendant(
          of: find.byType(SnackBar),
          matching: find.text('Your account has been deleted.'),
        ),
        findsOneWidget,
      );
      expectDeviceCleaned();
    });

    testWidgets('cancelling either step changes nothing', (tester) async {
      await openProfile(tester);

      await tester.ensureVisible(find.text('Delete account'));
      await tester.tap(find.text('Delete account'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Cancel'));
      await tester.pumpAndSettle();
      expect(find.byType(AlertDialog), findsNothing);

      await openConfirm(tester);
      await tester.enterText(find.byType(TextField), 'sara');
      await tester.pump();
      await tester.tap(find.text('Cancel'));
      await tester.pumpAndSettle();

      expect(find.byType(AlertDialog), findsNothing);
      expect(auth.deleteMyAccountCalls, 0);
      expectDeviceUntouched();
    });

    testWidgets('a failure stays in the dialog and can be retried', (
      tester,
    ) async {
      auth.deleteMyAccountFailures.add(AuthFailure.network);
      final container = await openProfile(tester);
      await openConfirm(tester);
      await tester.enterText(find.byType(TextField), 'sara');
      await tester.pump();

      await tester.tap(deleteButton());
      await tester.pumpAndSettle();
      expect(find.byType(FormErrorBanner), findsOneWidget);
      expect(container.read(isSignedInProvider), isTrue);
      expectDeviceUntouched();

      await tester.tap(deleteButton());
      await tester.pumpAndSettle();
      expect(currentLocation(container), AppRoutes.home);
      expect(container.read(isSignedInProvider), isFalse);
    });

    testWidgets('cannot be dismissed or sent twice while deleting', (
      tester,
    ) async {
      final gate = auth.deleteMyAccountGate = Completer<void>();
      await openProfile(tester);
      await openConfirm(tester);
      await tester.enterText(find.byType(TextField), 'sara');
      await tester.pump();

      await tester.tap(deleteButton());
      await tester.pump();
      expect(find.bySemanticsLabel('Deleting your account'), findsOneWidget);
      await tester.tapAt(const Offset(5, 5));
      await tester.pump(const Duration(seconds: 1));
      expect(find.byType(AlertDialog), findsOneWidget);
      expect(auth.deleteMyAccountCalls, 1);

      gate.complete();
      await tester.pumpAndSettle();
      expect(find.byType(AlertDialog), findsNothing);
    });

    testWidgets('is red text, in Arabic too', (tester) async {
      await openProfile(tester, locale: AppLocales.arabic);

      final button = tester.widget<TextButton>(
        find.widgetWithText(TextButton, 'حذف الحساب'),
      );
      expect(
        button.style?.foregroundColor?.resolve({}),
        const Color(0xFFB3261E),
      );

      await tester.ensureVisible(find.text('حذف الحساب'));
      await tester.tap(find.text('حذف الحساب'));
      await tester.pumpAndSettle();
      expect(find.text('ما سيُحذف'), findsOneWidget);
      expect(find.text('ما سيبقى'), findsOneWidget);
    });

    testWidgets('guests do not see it', (tester) async {
      auth = FakeAuthRepository();
      await openProfile(tester);

      expect(find.text('Delete account'), findsNothing);
    });
  });
}
