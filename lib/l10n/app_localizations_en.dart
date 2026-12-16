// ignore: unused_import
import 'package:intl/intl.dart' as intl;

import 'app_localizations.dart';

// ignore_for_file: type=lint

/// The translations for English (`en`).
class AppLocalizationsEn extends AppLocalizations {
  AppLocalizationsEn([String locale = 'en']) : super(locale);

  @override
  String get appTitle => 'Doodle Rooms';

  @override
  String homeGreeting(String name) {
    return 'Hi, $name';
  }

  @override
  String get homeSubtitle => 'What shall we draw today?';

  @override
  String profileAvatarLabel(String name) {
    return 'Profile picture of $name';
  }

  @override
  String get notificationsLabel => 'Notifications';

  @override
  String get notificationsUnreadLabel =>
      'Notifications, you have new notifications';

  @override
  String get createBoardTitle => 'Create a new board';

  @override
  String get createBoardTag => 'Start fresh';

  @override
  String get createBoardButtonLabel => 'Create a new board';

  @override
  String get joinByCodeTitle => 'Join with code';

  @override
  String get joinByCodeSubtitle => 'Code or invite link';

  @override
  String get joinRandomTitle => 'Random join';

  @override
  String get joinRandomSubtitle => 'Open public room';

  @override
  String get activeBoardsTitle => 'My active boards';

  @override
  String get viewAll => 'View all';

  @override
  String boardMembers(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count members',
      one: '1 member',
    );
    return '$_temp0';
  }

  @override
  String boardEditedAgo(int minutes) {
    String _temp0 = intl.Intl.pluralLogic(
      minutes,
      locale: localeName,
      other: 'Edited $minutes minutes ago',
      one: 'Edited 1 minute ago',
    );
    return '$_temp0';
  }

  @override
  String get navHome => 'Home';

  @override
  String get navCommunity => 'Community';

  @override
  String get navCreate => 'Create';

  @override
  String get navProfile => 'Profile';

  @override
  String get createScreenTitle => 'New board';

  @override
  String get joinScreenTitle => 'Join a room';

  @override
  String get communityScreenTitle => 'Community';

  @override
  String get profileScreenTitle => 'Profile';

  @override
  String get comingSoon => 'This feature is under development.';

  @override
  String get backLabel => 'Back';

  @override
  String get languageTitle => 'Language';

  @override
  String get languageArabic => 'العربية';

  @override
  String get languageEnglish => 'English';
}
