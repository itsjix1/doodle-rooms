import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:intl/intl.dart' as intl;

import 'app_localizations_ar.dart';
import 'app_localizations_en.dart';

// ignore_for_file: type=lint

/// Callers can lookup localized strings with an instance of AppLocalizations
/// returned by `AppLocalizations.of(context)`.
///
/// Applications need to include `AppLocalizations.delegate()` in their app's
/// `localizationDelegates` list, and the locales they support in the app's
/// `supportedLocales` list. For example:
///
/// ```dart
/// import 'l10n/app_localizations.dart';
///
/// return MaterialApp(
///   localizationsDelegates: AppLocalizations.localizationsDelegates,
///   supportedLocales: AppLocalizations.supportedLocales,
///   home: MyApplicationHome(),
/// );
/// ```
///
/// ## Update pubspec.yaml
///
/// Please make sure to update your pubspec.yaml to include the following
/// packages:
///
/// ```yaml
/// dependencies:
///   # Internationalization support.
///   flutter_localizations:
///     sdk: flutter
///   intl: any # Use the pinned version from flutter_localizations
///
///   # Rest of dependencies
/// ```
///
/// ## iOS Applications
///
/// iOS applications define key application metadata, including supported
/// locales, in an Info.plist file that is built into the application bundle.
/// To configure the locales supported by your app, you’ll need to edit this
/// file.
///
/// First, open your project’s ios/Runner.xcworkspace Xcode workspace file.
/// Then, in the Project Navigator, open the Info.plist file under the Runner
/// project’s Runner folder.
///
/// Next, select the Information Property List item, select Add Item from the
/// Editor menu, then select Localizations from the pop-up menu.
///
/// Select and expand the newly-created Localizations item then, for each
/// locale your application supports, add a new item and select the locale
/// you wish to add from the pop-up menu in the Value field. This list should
/// be consistent with the languages listed in the AppLocalizations.supportedLocales
/// property.
abstract class AppLocalizations {
  AppLocalizations(String locale)
    : localeName = intl.Intl.canonicalizedLocale(locale.toString());

  final String localeName;

  static AppLocalizations of(BuildContext context) {
    return Localizations.of<AppLocalizations>(context, AppLocalizations)!;
  }

  static const LocalizationsDelegate<AppLocalizations> delegate =
      _AppLocalizationsDelegate();

  /// A list of this localizations delegate along with the default localizations
  /// delegates.
  ///
  /// Returns a list of localizations delegates containing this delegate along with
  /// GlobalMaterialLocalizations.delegate, GlobalCupertinoLocalizations.delegate,
  /// and GlobalWidgetsLocalizations.delegate.
  ///
  /// Additional delegates can be added by appending to this list in
  /// MaterialApp. This list does not have to be used at all if a custom list
  /// of delegates is preferred or required.
  static const List<LocalizationsDelegate<dynamic>> localizationsDelegates =
      <LocalizationsDelegate<dynamic>>[
        delegate,
        GlobalMaterialLocalizations.delegate,
        GlobalCupertinoLocalizations.delegate,
        GlobalWidgetsLocalizations.delegate,
      ];

  /// A list of this localizations delegate's supported locales.
  static const List<Locale> supportedLocales = <Locale>[
    Locale('ar'),
    Locale('en'),
  ];

  /// Application name.
  ///
  /// In en, this message translates to:
  /// **'Doodle Rooms'**
  String get appTitle;

  /// Greeting at the top of the home screen.
  ///
  /// In en, this message translates to:
  /// **'Hi, {name}'**
  String homeGreeting(String name);

  /// Subtitle under the home greeting.
  ///
  /// In en, this message translates to:
  /// **'What shall we draw today?'**
  String get homeSubtitle;

  /// Semantic label for the user avatar.
  ///
  /// In en, this message translates to:
  /// **'Profile picture of {name}'**
  String profileAvatarLabel(String name);

  /// Semantic label for the notifications button.
  ///
  /// In en, this message translates to:
  /// **'Notifications'**
  String get notificationsLabel;

  /// Semantic label for the notifications button when unread items exist.
  ///
  /// In en, this message translates to:
  /// **'Notifications, you have new notifications'**
  String get notificationsUnreadLabel;

  /// Title of the main create card.
  ///
  /// In en, this message translates to:
  /// **'Create a new board'**
  String get createBoardTitle;

  /// Small label on the create card.
  ///
  /// In en, this message translates to:
  /// **'Start fresh'**
  String get createBoardTag;

  /// Semantic label for the round plus button.
  ///
  /// In en, this message translates to:
  /// **'Create a new board'**
  String get createBoardButtonLabel;

  /// Title of the join-by-code card.
  ///
  /// In en, this message translates to:
  /// **'Join with code'**
  String get joinByCodeTitle;

  /// Subtitle of the join-by-code card.
  ///
  /// In en, this message translates to:
  /// **'Code or invite link'**
  String get joinByCodeSubtitle;

  /// Title of the random join card.
  ///
  /// In en, this message translates to:
  /// **'Random join'**
  String get joinRandomTitle;

  /// Subtitle of the random join card.
  ///
  /// In en, this message translates to:
  /// **'Open public room'**
  String get joinRandomSubtitle;

  /// Section header for active boards.
  ///
  /// In en, this message translates to:
  /// **'My active boards'**
  String get activeBoardsTitle;

  /// Link to see the full list.
  ///
  /// In en, this message translates to:
  /// **'View all'**
  String get viewAll;

  /// Number of members in a board.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{1 member} other{{count} members}}'**
  String boardMembers(int count);

  /// How long ago a board was last edited.
  ///
  /// In en, this message translates to:
  /// **'{minutes, plural, =1{Edited 1 minute ago} other{Edited {minutes} minutes ago}}'**
  String boardEditedAgo(int minutes);

  /// Bottom navigation: home tab.
  ///
  /// In en, this message translates to:
  /// **'Home'**
  String get navHome;

  /// Bottom navigation: community tab.
  ///
  /// In en, this message translates to:
  /// **'Community'**
  String get navCommunity;

  /// Bottom navigation: create tab.
  ///
  /// In en, this message translates to:
  /// **'Create'**
  String get navCreate;

  /// Bottom navigation: profile tab.
  ///
  /// In en, this message translates to:
  /// **'Profile'**
  String get navProfile;

  /// Title of the create screen.
  ///
  /// In en, this message translates to:
  /// **'New board'**
  String get createScreenTitle;

  /// Title of the join screen.
  ///
  /// In en, this message translates to:
  /// **'Join a room'**
  String get joinScreenTitle;

  /// Title of the community screen.
  ///
  /// In en, this message translates to:
  /// **'Community'**
  String get communityScreenTitle;

  /// Title of the profile screen.
  ///
  /// In en, this message translates to:
  /// **'Profile'**
  String get profileScreenTitle;

  /// Body text for placeholder screens.
  ///
  /// In en, this message translates to:
  /// **'This feature is under development.'**
  String get comingSoon;

  /// Semantic label for the back button.
  ///
  /// In en, this message translates to:
  /// **'Back'**
  String get backLabel;

  /// Language setting heading.
  ///
  /// In en, this message translates to:
  /// **'Language'**
  String get languageTitle;

  /// Arabic language name, always written in Arabic.
  ///
  /// In en, this message translates to:
  /// **'العربية'**
  String get languageArabic;

  /// English language name, always written in English.
  ///
  /// In en, this message translates to:
  /// **'English'**
  String get languageEnglish;
}

class _AppLocalizationsDelegate
    extends LocalizationsDelegate<AppLocalizations> {
  const _AppLocalizationsDelegate();

  @override
  Future<AppLocalizations> load(Locale locale) {
    return SynchronousFuture<AppLocalizations>(lookupAppLocalizations(locale));
  }

  @override
  bool isSupported(Locale locale) =>
      <String>['ar', 'en'].contains(locale.languageCode);

  @override
  bool shouldReload(_AppLocalizationsDelegate old) => false;
}

AppLocalizations lookupAppLocalizations(Locale locale) {
  // Lookup logic when only language code is specified.
  switch (locale.languageCode) {
    case 'ar':
      return AppLocalizationsAr();
    case 'en':
      return AppLocalizationsEn();
  }

  throw FlutterError(
    'AppLocalizations.delegate failed to load unsupported locale "$locale". This is likely '
    'an issue with the localizations generation tool. Please file an issue '
    'on GitHub with a reproducible sample app and the gen-l10n configuration '
    'that was used.',
  );
}
