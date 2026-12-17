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

  /// Home greeting while the user's name is not available.
  ///
  /// In en, this message translates to:
  /// **'Hi!'**
  String get homeGreetingNoName;

  /// Short tagline on the welcome screen.
  ///
  /// In en, this message translates to:
  /// **'Draw together with friends in shared rooms.'**
  String get welcomeTagline;

  /// Welcome screen button that opens sign-up.
  ///
  /// In en, this message translates to:
  /// **'Create account'**
  String get welcomeCreateAccount;

  /// Welcome screen button and links that open sign-in.
  ///
  /// In en, this message translates to:
  /// **'Sign in'**
  String get welcomeSignIn;

  /// Sign-up screen title.
  ///
  /// In en, this message translates to:
  /// **'Create your account'**
  String get signUpTitle;

  /// Sign-up screen subtitle.
  ///
  /// In en, this message translates to:
  /// **'It only takes a minute.'**
  String get signUpSubtitle;

  /// Sign-up form submit button.
  ///
  /// In en, this message translates to:
  /// **'Create account'**
  String get signUpSubmit;

  /// Shown before the sign-in link on the sign-up screen.
  ///
  /// In en, this message translates to:
  /// **'Already have an account?'**
  String get haveAccountPrompt;

  /// Display name field label.
  ///
  /// In en, this message translates to:
  /// **'Display name'**
  String get displayNameLabel;

  /// Display name field helper text.
  ///
  /// In en, this message translates to:
  /// **'How your friends will see you'**
  String get displayNameHelper;

  /// Username field label.
  ///
  /// In en, this message translates to:
  /// **'Username'**
  String get usernameLabel;

  /// Username field helper text.
  ///
  /// In en, this message translates to:
  /// **'3–20 characters: lowercase English letters, numbers and _'**
  String get usernameHelper;

  /// Shown while checking if a username is free.
  ///
  /// In en, this message translates to:
  /// **'Checking availability…'**
  String get usernameChecking;

  /// Shown when the username is free.
  ///
  /// In en, this message translates to:
  /// **'This username is available'**
  String get usernameAvailable;

  /// Shown when the username is already used.
  ///
  /// In en, this message translates to:
  /// **'This username is taken. Try another one.'**
  String get usernameTaken;

  /// Shown when the availability check fails.
  ///
  /// In en, this message translates to:
  /// **'Couldn\'t check availability right now.'**
  String get usernameCheckFailed;

  /// Email field label.
  ///
  /// In en, this message translates to:
  /// **'Email'**
  String get emailLabel;

  /// Password field label.
  ///
  /// In en, this message translates to:
  /// **'Password'**
  String get passwordLabel;

  /// Password field helper text.
  ///
  /// In en, this message translates to:
  /// **'At least {min} characters'**
  String passwordHelper(int min);

  /// Semantic label of the button that reveals the password.
  ///
  /// In en, this message translates to:
  /// **'Show password'**
  String get showPassword;

  /// Semantic label of the button that hides the password.
  ///
  /// In en, this message translates to:
  /// **'Hide password'**
  String get hidePassword;

  /// Birth date field label.
  ///
  /// In en, this message translates to:
  /// **'Date of birth'**
  String get birthDateLabel;

  /// Birth date field hint when empty.
  ///
  /// In en, this message translates to:
  /// **'Select your date of birth'**
  String get birthDateHint;

  /// Birth date privacy note.
  ///
  /// In en, this message translates to:
  /// **'Only used to confirm your age. Never shown to others.'**
  String get birthDateHelper;

  /// Validation: display name empty.
  ///
  /// In en, this message translates to:
  /// **'Enter a display name.'**
  String get errorDisplayNameEmpty;

  /// Validation: display name too long.
  ///
  /// In en, this message translates to:
  /// **'Display name can be at most {max} characters.'**
  String errorDisplayNameTooLong(int max);

  /// Validation: username empty.
  ///
  /// In en, this message translates to:
  /// **'Choose a username.'**
  String get errorUsernameEmpty;

  /// Validation: username too short.
  ///
  /// In en, this message translates to:
  /// **'Username must be at least {min} characters.'**
  String errorUsernameTooShort(int min);

  /// Validation: username too long.
  ///
  /// In en, this message translates to:
  /// **'Username can be at most {max} characters.'**
  String errorUsernameTooLong(int max);

  /// Validation: username has invalid characters.
  ///
  /// In en, this message translates to:
  /// **'Use only lowercase English letters, numbers and _.'**
  String get errorUsernameInvalid;

  /// Validation: email empty.
  ///
  /// In en, this message translates to:
  /// **'Enter your email.'**
  String get errorEmailEmpty;

  /// Validation: email invalid.
  ///
  /// In en, this message translates to:
  /// **'Enter a valid email address.'**
  String get errorEmailInvalid;

  /// Validation: password empty.
  ///
  /// In en, this message translates to:
  /// **'Enter a password.'**
  String get errorPasswordEmpty;

  /// Validation: password too short.
  ///
  /// In en, this message translates to:
  /// **'Password must be at least {min} characters.'**
  String errorPasswordTooShort(int min);

  /// Validation: confirm password differs.
  ///
  /// In en, this message translates to:
  /// **'Passwords don\'t match.'**
  String get errorPasswordsDontMatch;

  /// Validation: birth date missing.
  ///
  /// In en, this message translates to:
  /// **'Select your date of birth.'**
  String get errorBirthDateMissing;

  /// Validation: birth date in the future.
  ///
  /// In en, this message translates to:
  /// **'Date of birth can\'t be in the future.'**
  String get errorBirthDateInFuture;

  /// Validation: user is younger than the minimum age.
  ///
  /// In en, this message translates to:
  /// **'Sorry, you need to be at least {age} to join. We\'d love to see you when you\'re older!'**
  String errorTooYoung(int age);

  /// Validation: verification code is not 6 digits.
  ///
  /// In en, this message translates to:
  /// **'Enter the 6-digit code.'**
  String get errorOtpInvalid;

  /// Verify email screen title.
  ///
  /// In en, this message translates to:
  /// **'Check your email'**
  String get verifyEmailTitle;

  /// Verify email instructions, followed by the email address.
  ///
  /// In en, this message translates to:
  /// **'Enter the 6-digit code we sent to:'**
  String get verifyEmailMessage;

  /// Verification code field label.
  ///
  /// In en, this message translates to:
  /// **'Verification code'**
  String get codeFieldLabel;

  /// Button that submits a verification code.
  ///
  /// In en, this message translates to:
  /// **'Verify'**
  String get verifyButton;

  /// Button that sends a new code.
  ///
  /// In en, this message translates to:
  /// **'Resend code'**
  String get resendCode;

  /// Disabled resend button with the remaining cooldown.
  ///
  /// In en, this message translates to:
  /// **'{seconds, plural, =1{Resend code in 1 second} other{Resend code in {seconds} seconds}}'**
  String resendCodeIn(int seconds);

  /// Confirmation after resending a code.
  ///
  /// In en, this message translates to:
  /// **'We sent you a new code.'**
  String get codeResent;

  /// Sign-in screen title.
  ///
  /// In en, this message translates to:
  /// **'Welcome back'**
  String get signInTitle;

  /// Sign-in screen subtitle.
  ///
  /// In en, this message translates to:
  /// **'Sign in to keep drawing.'**
  String get signInSubtitle;

  /// Sign-in form submit button.
  ///
  /// In en, this message translates to:
  /// **'Sign in'**
  String get signInSubmit;

  /// Link from sign-in to password reset.
  ///
  /// In en, this message translates to:
  /// **'Forgot password?'**
  String get forgotPasswordLink;

  /// Shown before the sign-up link on the sign-in screen.
  ///
  /// In en, this message translates to:
  /// **'Don\'t have an account?'**
  String get noAccountPrompt;

  /// Shown when signing in before confirming the email.
  ///
  /// In en, this message translates to:
  /// **'Your email isn\'t confirmed yet. Enter the code we sent you.'**
  String get emailNotConfirmedCodeSent;

  /// Password reset screen title.
  ///
  /// In en, this message translates to:
  /// **'Reset your password'**
  String get forgotPasswordTitle;

  /// Password reset, email step instructions.
  ///
  /// In en, this message translates to:
  /// **'Enter your account email and we\'ll send you a 6-digit code.'**
  String get forgotPasswordEmailMessage;

  /// Password reset, send code button.
  ///
  /// In en, this message translates to:
  /// **'Send code'**
  String get sendCodeButton;

  /// Password reset, code step instructions, followed by the email address.
  ///
  /// In en, this message translates to:
  /// **'If an account exists for this email, we sent a 6-digit code to:'**
  String get forgotPasswordCodeMessage;

  /// Password reset, go back to the email step.
  ///
  /// In en, this message translates to:
  /// **'Use a different email'**
  String get useDifferentEmail;

  /// Password reset, new password step title.
  ///
  /// In en, this message translates to:
  /// **'Choose a new password'**
  String get newPasswordTitle;

  /// New password field label.
  ///
  /// In en, this message translates to:
  /// **'New password'**
  String get newPasswordLabel;

  /// Confirm password field label.
  ///
  /// In en, this message translates to:
  /// **'Confirm password'**
  String get confirmPasswordLabel;

  /// Password reset, save button.
  ///
  /// In en, this message translates to:
  /// **'Save password'**
  String get savePasswordButton;

  /// Confirmation after changing the password.
  ///
  /// In en, this message translates to:
  /// **'Your password has been updated.'**
  String get passwordUpdated;

  /// Profile screen sign-out button.
  ///
  /// In en, this message translates to:
  /// **'Sign out'**
  String get signOut;

  /// Auth error: wrong email or password.
  ///
  /// In en, this message translates to:
  /// **'Incorrect email or password.'**
  String get authErrorInvalidCredentials;

  /// Auth error: email not confirmed.
  ///
  /// In en, this message translates to:
  /// **'Please confirm your email first.'**
  String get authErrorEmailNotConfirmed;

  /// Auth error: email already registered.
  ///
  /// In en, this message translates to:
  /// **'An account with this email already exists. Try signing in.'**
  String get authErrorEmailAlreadyRegistered;

  /// Auth error: weak password.
  ///
  /// In en, this message translates to:
  /// **'This password is too weak. Try a longer one that mixes letters and numbers.'**
  String get authErrorWeakPassword;

  /// Auth error: new password equals the old one.
  ///
  /// In en, this message translates to:
  /// **'Your new password must be different from your old one.'**
  String get authErrorSamePassword;

  /// Auth error: wrong or expired code.
  ///
  /// In en, this message translates to:
  /// **'This code is incorrect or has expired.'**
  String get authErrorInvalidCode;

  /// Auth error: invalid email.
  ///
  /// In en, this message translates to:
  /// **'This email address isn\'t valid.'**
  String get authErrorInvalidEmail;

  /// Auth error: rate limited.
  ///
  /// In en, this message translates to:
  /// **'Too many attempts. Please wait a moment and try again.'**
  String get authErrorTooManyRequests;

  /// Auth error: the server rejected the sign-up data.
  ///
  /// In en, this message translates to:
  /// **'We couldn\'t create your account. Please check your details and try again.'**
  String get authErrorSignUpRejected;

  /// Auth error: sign-ups disabled.
  ///
  /// In en, this message translates to:
  /// **'New sign-ups are closed right now.'**
  String get authErrorSignUpDisabled;

  /// Auth error: network problem.
  ///
  /// In en, this message translates to:
  /// **'No connection. Check your internet and try again.'**
  String get authErrorNetwork;

  /// Auth error: anything unexpected.
  ///
  /// In en, this message translates to:
  /// **'Something went wrong. Please try again.'**
  String get authErrorUnknown;

  /// Title shown when the app configuration is missing.
  ///
  /// In en, this message translates to:
  /// **'Can\'t start the app'**
  String get configErrorTitle;

  /// Message shown when the app configuration is missing.
  ///
  /// In en, this message translates to:
  /// **'The app can\'t connect to its server right now. Please update the app or try again later.'**
  String get configErrorMessage;

  /// Home greeting for guests (signed-out users).
  ///
  /// In en, this message translates to:
  /// **'Welcome'**
  String get homeGreetingGuest;

  /// Semantic label for the generic guest avatar.
  ///
  /// In en, this message translates to:
  /// **'Guest'**
  String get guestAvatarLabel;

  /// Welcome screen link that returns to the app without an account.
  ///
  /// In en, this message translates to:
  /// **'Continue as guest'**
  String get welcomeContinueAsGuest;

  /// Title of the sheet shown when a guest tries an action that needs an account.
  ///
  /// In en, this message translates to:
  /// **'Sign up to continue'**
  String get accountGateTitle;

  /// Explains why the action needs an account.
  ///
  /// In en, this message translates to:
  /// **'Create a free account to make boards, join rooms and keep your drawings.'**
  String get accountGateMessage;

  /// Dismisses the sign-up sheet.
  ///
  /// In en, this message translates to:
  /// **'Not now'**
  String get accountGateNotNow;

  /// Empty state title for a guest's active boards.
  ///
  /// In en, this message translates to:
  /// **'Your boards will live here'**
  String get guestBoardsTitle;

  /// Empty state message for a guest's active boards.
  ///
  /// In en, this message translates to:
  /// **'Sign up to create boards and come back to them anytime.'**
  String get guestBoardsMessage;

  /// Profile card title for guests.
  ///
  /// In en, this message translates to:
  /// **'You\'re browsing as a guest'**
  String get guestProfileTitle;

  /// Profile card message for guests.
  ///
  /// In en, this message translates to:
  /// **'Create an account to draw with friends and save your work.'**
  String get guestProfileMessage;

  /// Google sign-in button. Keep the word Google in Latin letters, as Google's branding requires.
  ///
  /// In en, this message translates to:
  /// **'Continue with Google'**
  String get continueWithGoogle;

  /// Separator between the Google button and the email form.
  ///
  /// In en, this message translates to:
  /// **'or'**
  String get orDivider;

  /// Title of the screen where a Google user finishes creating their account.
  ///
  /// In en, this message translates to:
  /// **'Complete your account'**
  String get onboardingTitle;

  /// Subtitle of the account completion screen.
  ///
  /// In en, this message translates to:
  /// **'Just a few details and you\'re ready to draw.'**
  String get onboardingSubtitle;

  /// Account completion submit button.
  ///
  /// In en, this message translates to:
  /// **'Continue'**
  String get onboardingSubmit;

  /// Title shown when a Google user is younger than the minimum age.
  ///
  /// In en, this message translates to:
  /// **'Sorry, you can\'t join yet'**
  String get underAgeTitle;

  /// Explains that the user is too young and that their data was not kept.
  ///
  /// In en, this message translates to:
  /// **'You need to be at least {age} years old to use the app. We haven\'t kept any of your details. We\'d love to see you when you\'re older!'**
  String underAgeMessage(int age);

  /// Shown while the account of an under-age user is being deleted.
  ///
  /// In en, this message translates to:
  /// **'Removing your details…'**
  String get underAgeDeleting;

  /// Closes the under-age message and returns to the app as a guest.
  ///
  /// In en, this message translates to:
  /// **'OK'**
  String get underAgeDone;

  /// Shown when deleting an under-age user's account fails.
  ///
  /// In en, this message translates to:
  /// **'We couldn\'t finish removing your details. Check your connection and try again.'**
  String get underAgeDeleteFailed;

  /// Generic retry button.
  ///
  /// In en, this message translates to:
  /// **'Try again'**
  String get retry;

  /// Auth error: Google sign-in failed.
  ///
  /// In en, this message translates to:
  /// **'Couldn\'t sign in with Google. Please try again.'**
  String get authErrorGoogleSignInFailed;

  /// Auth error: the server rejected the display name.
  ///
  /// In en, this message translates to:
  /// **'This display name can\'t be used. Try another one.'**
  String get authErrorInvalidDisplayName;

  /// Auth error: the server rejected the birth date.
  ///
  /// In en, this message translates to:
  /// **'Check your date of birth and try again.'**
  String get authErrorInvalidBirthDate;

  /// Auth error: the account was already completed.
  ///
  /// In en, this message translates to:
  /// **'Your account is already set up.'**
  String get authErrorProfileAlreadyExists;

  /// Auth error: no signed-in user, or the account no longer exists.
  ///
  /// In en, this message translates to:
  /// **'Your session has ended. Please sign in again.'**
  String get authErrorNotSignedIn;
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
