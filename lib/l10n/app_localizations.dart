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
  /// **'{count, plural, =1{Notifications, 1 new} other{Notifications, {count} new}}'**
  String notificationsUnreadLabel(int count);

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

  /// Number of members in a board.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{1 member} other{{count} members}}'**
  String boardMembers(int count);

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

  /// Bottom navigation: profile tab. Keep it short: it must fit the selected pill.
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

  /// Username field helper text. Keep the no-break space before _ so it never sits alone on a line.
  ///
  /// In en, this message translates to:
  /// **'3–20 characters: a–z, 0–9 and _'**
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

  /// Profile screen: opens the account deletion dialogs; also the title of the first one.
  ///
  /// In en, this message translates to:
  /// **'Delete account'**
  String get deleteAccount;

  /// Account deletion dialog: first line.
  ///
  /// In en, this message translates to:
  /// **'This can\'t be undone.'**
  String get deleteAccountIntro;

  /// Account deletion dialog: heading of the deleted things.
  ///
  /// In en, this message translates to:
  /// **'What gets deleted'**
  String get deleteAccountGoneTitle;

  /// Account deletion dialog: deleted item.
  ///
  /// In en, this message translates to:
  /// **'Your account: email, name, username and date of birth'**
  String get deleteAccountGoneAccount;

  /// Account deletion dialog: deleted item.
  ///
  /// In en, this message translates to:
  /// **'Boards where you\'re the only member, with everything on them'**
  String get deleteAccountGoneBoards;

  /// Account deletion dialog: deleted item.
  ///
  /// In en, this message translates to:
  /// **'Unsaved drafts on this device'**
  String get deleteAccountGoneDrafts;

  /// Account deletion dialog: heading of the things that stay.
  ///
  /// In en, this message translates to:
  /// **'What stays'**
  String get deleteAccountStaysTitle;

  /// Account deletion dialog: item that stays.
  ///
  /// In en, this message translates to:
  /// **'Boards you share with others. The ones you own go to another member'**
  String get deleteAccountStaysBoards;

  /// Account deletion dialog: item that stays.
  ///
  /// In en, this message translates to:
  /// **'Your drawings and notes on shared boards, without your name'**
  String get deleteAccountStaysStrokes;

  /// Account deletion dialog: go to the confirmation step.
  ///
  /// In en, this message translates to:
  /// **'Continue'**
  String get deleteAccountContinue;

  /// Title of the second account deletion dialog.
  ///
  /// In en, this message translates to:
  /// **'Confirm deletion'**
  String get deleteAccountConfirmTitle;

  /// Second account deletion dialog. The username is shown on the next line.
  ///
  /// In en, this message translates to:
  /// **'To delete your account for good, type your username:'**
  String get deleteAccountConfirmMessage;

  /// Button that deletes the account.
  ///
  /// In en, this message translates to:
  /// **'Delete my account'**
  String get deleteAccountConfirmButton;

  /// Accessibility label of the progress indicator while the account is deleted.
  ///
  /// In en, this message translates to:
  /// **'Deleting your account'**
  String get deleteAccountInProgress;

  /// Message on the home screen after the account was deleted.
  ///
  /// In en, this message translates to:
  /// **'Your account has been deleted.'**
  String get deleteAccountDone;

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

  /// Last activity on a board, less than a minute ago. Shown after a clock icon.
  ///
  /// In en, this message translates to:
  /// **'Just now'**
  String get boardActiveJustNow;

  /// How long ago a board last had activity, in minutes. Shown after a clock icon.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{1 minute ago} other{{count} minutes ago}}'**
  String boardActiveMinutesAgo(int count);

  /// How long ago a board last had activity, in hours. Shown after a clock icon.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{1 hour ago} other{{count} hours ago}}'**
  String boardActiveHoursAgo(int count);

  /// How long ago a board last had activity, in days. Shown after a clock icon.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{1 day ago} other{{count} days ago}}'**
  String boardActiveDaysAgo(int count);

  /// Home: shown when the user has no active boards.
  ///
  /// In en, this message translates to:
  /// **'No active boards yet'**
  String get myBoardsEmptyTitle;

  /// Home: message under the empty boards title.
  ///
  /// In en, this message translates to:
  /// **'Create a new board or join your friends with a code.'**
  String get myBoardsEmptyMessage;

  /// Home: the list of boards failed to load.
  ///
  /// In en, this message translates to:
  /// **'Couldn\'t load your boards.'**
  String get myBoardsError;

  /// Semantic label of the boards placeholder while loading.
  ///
  /// In en, this message translates to:
  /// **'Loading your boards'**
  String get myBoardsLoading;

  /// Board type: an open canvas.
  ///
  /// In en, this message translates to:
  /// **'Free'**
  String get boardTypeFree;

  /// Description of the free draw board type.
  ///
  /// In en, this message translates to:
  /// **'An open canvas to draw on together, any way you like.'**
  String get boardTypeFreeDescription;

  /// Board type: a private shared scrapbook.
  ///
  /// In en, this message translates to:
  /// **'Scrapbook'**
  String get boardTypeScrapbook;

  /// Description of the scrapbook board type.
  ///
  /// In en, this message translates to:
  /// **'A private board for your photos, notes and drawings.'**
  String get boardTypeScrapbookDescription;

  /// Board type: a drawing challenge.
  ///
  /// In en, this message translates to:
  /// **'Challenge'**
  String get boardTypeChallenge;

  /// Description of the challenge board type.
  ///
  /// In en, this message translates to:
  /// **'Draw one idea against the clock: together, or each on your own.'**
  String get boardTypeChallengeDescription;

  /// Subtitle of the create board screen.
  ///
  /// In en, this message translates to:
  /// **'Pick how you\'ll draw, then invite your friends.'**
  String get createBoardSubtitle;

  /// Create board: heading of the type cards.
  ///
  /// In en, this message translates to:
  /// **'Board type'**
  String get boardTypeLabel;

  /// Create board: title field label.
  ///
  /// In en, this message translates to:
  /// **'Board name'**
  String get boardTitleLabel;

  /// Semantic label of the button that suggests another board name.
  ///
  /// In en, this message translates to:
  /// **'Suggest another name'**
  String get boardTitleShuffle;

  /// Suggested board names, shown in a shuffled order. index is 0 to 39.
  ///
  /// In en, this message translates to:
  /// **'{index, select, 0{Cats in space} 1{Summer sketches} 2{Dream city} 3{Color garden} 4{Under the sea} 5{Cute monsters} 6{Trip to the moon} 7{Friends\' doodles} 8{Candy world} 9{Happy dinosaurs} 10{Ghost café} 11{Whispering forest} 12{Cloud pirates} 13{Museum of odd things} 14{Midnight train} 15{Island without a map} 16{Robot learns to dance} 17{Raining stars} 18{Fox and umbrella} 19{Treehouse} 20{Mushroom party} 21{Secrets of the old drawer} 22{Planet market} 23{Dragon afraid of fire} 24{Messages in a bottle} 25{Upside-down city} 26{Penguin club} 27{Sleepless night} 28{Wizards\' library} 29{Whale in the sky} 30{Fancy frogs} 31{Kitchen heroes} 32{Portal to somewhere} 33{Tea with a monster} 34{Paper desert} 35{Turtle race} 36{Sunset colors} 37{Planet of lazy cats} 38{Boundless imagination} other{Last page of the notebook}}'**
  String boardTitleIdea(String index);

  /// Create board: the title is empty.
  ///
  /// In en, this message translates to:
  /// **'Give your board a name.'**
  String get errorBoardTitleEmpty;

  /// Create board: the title is too long.
  ///
  /// In en, this message translates to:
  /// **'The board name can\'t be longer than {max} characters.'**
  String errorBoardTitleTooLong(int max);

  /// Create board: heading of the player count choice.
  ///
  /// In en, this message translates to:
  /// **'Players'**
  String get playersLabel;

  /// Semantic label of a player count choice.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{1 player} other{{count} players}}'**
  String playersCount(int count);

  /// Create board: heading of the visibility choice.
  ///
  /// In en, this message translates to:
  /// **'Privacy'**
  String get visibilityLabel;

  /// Board visibility: only people with the code can join.
  ///
  /// In en, this message translates to:
  /// **'Private'**
  String get visibilityPrivate;

  /// Board visibility: anyone can join through random join.
  ///
  /// In en, this message translates to:
  /// **'Public'**
  String get visibilityPublic;

  /// Explains the private visibility.
  ///
  /// In en, this message translates to:
  /// **'Only people with the code can join.'**
  String get visibilityPrivateHint;

  /// Explains the public visibility.
  ///
  /// In en, this message translates to:
  /// **'Anyone can join it through “Random join”.'**
  String get visibilityPublicHint;

  /// Create board: info note about voice chat.
  ///
  /// In en, this message translates to:
  /// **'Voice chat is only available in private rooms.'**
  String get boardInfoVoice;

  /// Create board: info note about rooms ending after inactivity.
  ///
  /// In en, this message translates to:
  /// **'{days, plural, =1{Rooms end automatically after 1 day of inactivity.} other{Rooms end automatically after {days} days of inactivity.}}'**
  String boardInfoExpiry(int days);

  /// Create board: submit button.
  ///
  /// In en, this message translates to:
  /// **'Create board'**
  String get createBoardSubmit;

  /// Join screen heading.
  ///
  /// In en, this message translates to:
  /// **'Enter the board code'**
  String get joinCodeHeading;

  /// Join screen message under the heading.
  ///
  /// In en, this message translates to:
  /// **'Ask your friends for the 8-character code of their board. Older 6-character codes still work.'**
  String get joinCodeMessage;

  /// Join screen: code field label.
  ///
  /// In en, this message translates to:
  /// **'Board code'**
  String get joinCodeFieldLabel;

  /// Join screen: helper text under the code field.
  ///
  /// In en, this message translates to:
  /// **'English letters and numbers'**
  String get joinCodeHelper;

  /// Join screen: button that pastes the code from the clipboard.
  ///
  /// In en, this message translates to:
  /// **'Paste'**
  String get joinCodePaste;

  /// Join screen: submit button.
  ///
  /// In en, this message translates to:
  /// **'Join'**
  String get joinCodeSubmit;

  /// Quick match: shown while looking for a room.
  ///
  /// In en, this message translates to:
  /// **'Finding a room for you…'**
  String get quickMatchSearching;

  /// Quick match: no public board has a free seat.
  ///
  /// In en, this message translates to:
  /// **'No open rooms right now'**
  String get quickMatchEmptyTitle;

  /// Quick match: message under the empty title.
  ///
  /// In en, this message translates to:
  /// **'Create a public board and others can join you.'**
  String get quickMatchEmptyMessage;

  /// Quick match: button that opens the create screen with public selected.
  ///
  /// In en, this message translates to:
  /// **'Create a public board'**
  String get quickMatchCreatePublic;

  /// Room: label before the board code.
  ///
  /// In en, this message translates to:
  /// **'Code'**
  String get boardCodeLabel;

  /// Room: semantic label of the copy code button.
  ///
  /// In en, this message translates to:
  /// **'Copy code'**
  String get copyCode;

  /// Room: confirmation after copying the code.
  ///
  /// In en, this message translates to:
  /// **'Code copied.'**
  String get codeCopied;

  /// Room: semantic label of the share button.
  ///
  /// In en, this message translates to:
  /// **'Share'**
  String get shareBoard;

  /// Text shared to invite friends. The code must stay last.
  ///
  /// In en, this message translates to:
  /// **'Join me on “{title}” in Doodle Rooms! Code: {code}'**
  String boardShareText(String title, String code);

  /// Room: members out of the maximum number of players.
  ///
  /// In en, this message translates to:
  /// **'{count} of {max}'**
  String boardSeats(int count, int max);

  /// Room: members heading and sheet title.
  ///
  /// In en, this message translates to:
  /// **'Members'**
  String get membersTitle;

  /// Badge next to board admins.
  ///
  /// In en, this message translates to:
  /// **'Admin'**
  String get adminBadge;

  /// The current user in a member list.
  ///
  /// In en, this message translates to:
  /// **'{name} (you)'**
  String memberYou(String name);

  /// Semantic label of an admin avatar.
  ///
  /// In en, this message translates to:
  /// **'{name}, admin'**
  String memberAdminLabel(String name);

  /// Room: semantic label of the options menu.
  ///
  /// In en, this message translates to:
  /// **'Board options'**
  String get roomMenuLabel;

  /// Room menu: leave the board.
  ///
  /// In en, this message translates to:
  /// **'Leave board'**
  String get leaveBoard;

  /// Title of the leave confirmation.
  ///
  /// In en, this message translates to:
  /// **'Leave this board?'**
  String get leaveBoardConfirmTitle;

  /// Message of the leave confirmation.
  ///
  /// In en, this message translates to:
  /// **'You can come back with the code while the board is active.'**
  String get leaveBoardConfirmMessage;

  /// Confirm button of the leave confirmation.
  ///
  /// In en, this message translates to:
  /// **'Leave'**
  String get leaveBoardConfirm;

  /// Cancel button of dialogs.
  ///
  /// In en, this message translates to:
  /// **'Cancel'**
  String get cancel;

  /// Room menu: opens the members sheet (admins only).
  ///
  /// In en, this message translates to:
  /// **'Manage members'**
  String get manageMembers;

  /// Semantic label of the menu next to a member.
  ///
  /// In en, this message translates to:
  /// **'Options for {name}'**
  String memberActionsLabel(String name);

  /// Members sheet: make a member an admin.
  ///
  /// In en, this message translates to:
  /// **'Make admin'**
  String get promoteMember;

  /// Title of the promote confirmation.
  ///
  /// In en, this message translates to:
  /// **'Make {name} an admin?'**
  String promoteConfirmTitle(String name);

  /// Message of the promote confirmation.
  ///
  /// In en, this message translates to:
  /// **'Admins can manage the members of the board.'**
  String get promoteConfirmMessage;

  /// Confirm button of the promote confirmation.
  ///
  /// In en, this message translates to:
  /// **'Make admin'**
  String get promoteConfirm;

  /// Members sheet: remove a member.
  ///
  /// In en, this message translates to:
  /// **'Remove from board'**
  String get removeMember;

  /// Title of the remove confirmation.
  ///
  /// In en, this message translates to:
  /// **'Remove {name}?'**
  String removeConfirmTitle(String name);

  /// Message of the remove confirmation.
  ///
  /// In en, this message translates to:
  /// **'They can join again only if they have the code.'**
  String get removeConfirmMessage;

  /// Confirm button of the remove confirmation.
  ///
  /// In en, this message translates to:
  /// **'Remove'**
  String get removeConfirm;

  /// Room: the board cannot be opened.
  ///
  /// In en, this message translates to:
  /// **'This board doesn\'t exist, or you\'re no longer a member.'**
  String get roomNotFound;

  /// Room: loading the board failed.
  ///
  /// In en, this message translates to:
  /// **'Couldn\'t open this board.'**
  String get roomLoadError;

  /// Button that returns to the home screen.
  ///
  /// In en, this message translates to:
  /// **'Back to home'**
  String get backToHome;

  /// Board error: the account has no profile yet.
  ///
  /// In en, this message translates to:
  /// **'Finish setting up your account first.'**
  String get boardErrorProfileRequired;

  /// Board error: the server rejected the title.
  ///
  /// In en, this message translates to:
  /// **'This name can\'t be used. Try another one.'**
  String get boardErrorInvalidTitle;

  /// Board error: invalid type, players or visibility.
  ///
  /// In en, this message translates to:
  /// **'Check the board settings and try again.'**
  String get boardErrorInvalidSettings;

  /// Board error: the board type cannot be created yet.
  ///
  /// In en, this message translates to:
  /// **'This board type isn\'t available yet.'**
  String get boardErrorTypeNotAvailable;

  /// Board error: the user owns too many active boards.
  ///
  /// In en, this message translates to:
  /// **'You\'ve reached the limit of {max} active boards. Leave one to create a new one.'**
  String boardErrorTooManyBoards(int max);

  /// Board error: no board with this code.
  ///
  /// In en, this message translates to:
  /// **'We couldn\'t find a board with this code. Check it and try again.'**
  String get boardErrorNotFound;

  /// Board error: no free seat.
  ///
  /// In en, this message translates to:
  /// **'This board is full.'**
  String get boardErrorFull;

  /// Board error: the board is finished or expired.
  ///
  /// In en, this message translates to:
  /// **'This board has ended and can\'t be joined.'**
  String get boardErrorClosed;

  /// Board error: joining by code is blocked for a while after too many failed attempts.
  ///
  /// In en, this message translates to:
  /// **'Too many failed attempts. Try again in {minutes, plural, =1{1 minute} other{{minutes} minutes}}.'**
  String boardErrorTooManyAttempts(int minutes);

  /// Board error: the user is not a member.
  ///
  /// In en, this message translates to:
  /// **'You\'re no longer a member of this board.'**
  String get boardErrorNotAMember;

  /// Shown on the home screen after the user was removed from the board they had open (or left it on another device).
  ///
  /// In en, this message translates to:
  /// **'You\'re no longer a member of “{title}”.'**
  String removedFromBoard(String title);

  /// Board error: the action needs an admin.
  ///
  /// In en, this message translates to:
  /// **'Only admins can do this.'**
  String get boardErrorNotAdmin;

  /// Board error: the member already left.
  ///
  /// In en, this message translates to:
  /// **'This member is no longer on the board.'**
  String get boardErrorMemberNotFound;

  /// Board error: an admin tried to remove themselves.
  ///
  /// In en, this message translates to:
  /// **'You can\'t remove yourself. Use “Leave board” instead.'**
  String get boardErrorCannotRemoveSelf;

  /// Home: button of the empty boards state.
  ///
  /// In en, this message translates to:
  /// **'Start your first board'**
  String get myBoardsEmptyAction;

  /// Room: semantic label of the drawing surface.
  ///
  /// In en, this message translates to:
  /// **'Drawing canvas'**
  String get canvasLabel;

  /// Room: shown while the strokes load.
  ///
  /// In en, this message translates to:
  /// **'Loading the drawing…'**
  String get canvasLoading;

  /// Room: loading the strokes failed.
  ///
  /// In en, this message translates to:
  /// **'Couldn\'t load the drawing.'**
  String get canvasLoadError;

  /// Drawing toolbar: pen tool.
  ///
  /// In en, this message translates to:
  /// **'Pen'**
  String get toolPen;

  /// Drawing toolbar: marker tool (wide, see-through ink).
  ///
  /// In en, this message translates to:
  /// **'Marker'**
  String get toolMarker;

  /// Drawing toolbar: eraser tool.
  ///
  /// In en, this message translates to:
  /// **'Eraser'**
  String get toolEraser;

  /// Drawing toolbar: opens the choice between lines drawn by hand and shapes.
  ///
  /// In en, this message translates to:
  /// **'Shapes'**
  String get toolShapes;

  /// Label of the shapes button while a shape is chosen.
  ///
  /// In en, this message translates to:
  /// **'Shapes, {shape}'**
  String toolShapesWithShape(String shape);

  /// Shapes panel: lines drawn by hand, no shape.
  ///
  /// In en, this message translates to:
  /// **'Freehand'**
  String get shapeFreehand;

  /// Shapes panel.
  ///
  /// In en, this message translates to:
  /// **'Straight line'**
  String get shapeLine;

  /// Shapes panel.
  ///
  /// In en, this message translates to:
  /// **'Arrow'**
  String get shapeArrow;

  /// Shapes panel.
  ///
  /// In en, this message translates to:
  /// **'Rectangle'**
  String get shapeRectangle;

  /// Shapes panel.
  ///
  /// In en, this message translates to:
  /// **'Square'**
  String get shapeSquare;

  /// Shapes panel: a rectangle with round corners.
  ///
  /// In en, this message translates to:
  /// **'Rounded rectangle'**
  String get shapeRounded;

  /// Shapes panel.
  ///
  /// In en, this message translates to:
  /// **'Circle'**
  String get shapeCircle;

  /// Shapes panel.
  ///
  /// In en, this message translates to:
  /// **'Ellipse'**
  String get shapeEllipse;

  /// Shapes panel.
  ///
  /// In en, this message translates to:
  /// **'Hexagon'**
  String get shapeHexagon;

  /// Shapes panel.
  ///
  /// In en, this message translates to:
  /// **'Speech bubble'**
  String get shapeBubble;

  /// Takes back what was just done.
  ///
  /// In en, this message translates to:
  /// **'Undo'**
  String get undo;

  /// Drawing toolbar: redo a stroke taken back with undo.
  ///
  /// In en, this message translates to:
  /// **'Redo'**
  String get redo;

  /// Drawing toolbar: button and popover title for the brush size.
  ///
  /// In en, this message translates to:
  /// **'Brush size'**
  String get brushSize;

  /// Drawing colour name, for screen readers.
  ///
  /// In en, this message translates to:
  /// **'Black'**
  String get colorBlack;

  /// Drawing colour name, for screen readers.
  ///
  /// In en, this message translates to:
  /// **'White'**
  String get colorWhite;

  /// Colour name.
  ///
  /// In en, this message translates to:
  /// **'Red'**
  String get colorRed;

  /// Drawing colour name, for screen readers.
  ///
  /// In en, this message translates to:
  /// **'Pink'**
  String get colorPink;

  /// Drawing colour name, for screen readers.
  ///
  /// In en, this message translates to:
  /// **'Orange'**
  String get colorOrange;

  /// Drawing colour name, for screen readers.
  ///
  /// In en, this message translates to:
  /// **'Mustard'**
  String get colorMustard;

  /// Drawing colour name, for screen readers.
  ///
  /// In en, this message translates to:
  /// **'Teal'**
  String get colorTeal;

  /// Drawing colour name, for screen readers.
  ///
  /// In en, this message translates to:
  /// **'Lavender'**
  String get colorLavender;

  /// Drawing colour name, for screen readers.
  ///
  /// In en, this message translates to:
  /// **'Purple'**
  String get colorPurple;

  /// Drawing toolbar: opens the colour picker.
  ///
  /// In en, this message translates to:
  /// **'Custom color'**
  String get customColor;

  /// Drawing toolbar: the next touch on the canvas picks the colour that is there.
  ///
  /// In en, this message translates to:
  /// **'Pick a color from the drawing'**
  String get pickColorFromDrawing;

  /// Colour picker: sheet title.
  ///
  /// In en, this message translates to:
  /// **'Pick a color'**
  String get colorPickerTitle;

  /// Colour picker: hue slider label.
  ///
  /// In en, this message translates to:
  /// **'Hue'**
  String get colorPickerHue;

  /// Colour picker: label of the saturation and brightness square.
  ///
  /// In en, this message translates to:
  /// **'Brightness and saturation'**
  String get colorPickerShade;

  /// Colour picker: confirm button.
  ///
  /// In en, this message translates to:
  /// **'Done'**
  String get colorPickerDone;

  /// Room: save button in the top bar; also the save choice when leaving.
  ///
  /// In en, this message translates to:
  /// **'Save'**
  String get saveDrawing;

  /// Room: screen reader label of the save button with the number of unsaved strokes.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =0{Save, everything is saved} =1{Save, 1 unsaved stroke} other{Save, {count} unsaved strokes}}'**
  String saveDrawingLabel(int count);

  /// Room: screen reader label of the save button while saving.
  ///
  /// In en, this message translates to:
  /// **'Saving…'**
  String get savingDrawing;

  /// Room: confirmation after saving the drawing.
  ///
  /// In en, this message translates to:
  /// **'Saved.'**
  String get drawingSaved;

  /// Room: saving failed because of the network.
  ///
  /// In en, this message translates to:
  /// **'Couldn\'t save: no connection. Your drawing is still here, try again.'**
  String get saveFailedOffline;

  /// Board error: the board reached its stroke limit.
  ///
  /// In en, this message translates to:
  /// **'This board is full of drawings and can\'t take any more.'**
  String get boardErrorStrokeLimit;

  /// Board error: the server refused the strokes as malformed.
  ///
  /// In en, this message translates to:
  /// **'Something went wrong with this drawing. Try again.'**
  String get boardErrorInvalidDrawing;

  /// Room: banner when strokes from an earlier visit were restored from the device.
  ///
  /// In en, this message translates to:
  /// **'Unsaved draft'**
  String get draftBanner;

  /// Room: screen reader label of the button that hides the draft banner.
  ///
  /// In en, this message translates to:
  /// **'Hide'**
  String get draftBannerDismiss;

  /// Room: dialog title when leaving with unsaved strokes.
  ///
  /// In en, this message translates to:
  /// **'You have an unsaved drawing'**
  String get leaveUnsavedTitle;

  /// Room: dialog message when leaving with unsaved strokes.
  ///
  /// In en, this message translates to:
  /// **'Save it to the board, keep it as a draft on this device, or discard it.'**
  String get leaveUnsavedMessage;

  /// Room: leave dialog choice that keeps the strokes on the device.
  ///
  /// In en, this message translates to:
  /// **'Keep as draft'**
  String get leaveKeepDraft;

  /// Room: leave dialog choice that throws the unsaved strokes away.
  ///
  /// In en, this message translates to:
  /// **'Discard'**
  String get leaveDiscard;

  /// Room menu: vote to finish the board.
  ///
  /// In en, this message translates to:
  /// **'Vote to finish'**
  String get finishVote;

  /// Room menu: take back the vote to finish the board.
  ///
  /// In en, this message translates to:
  /// **'Withdraw my vote'**
  String get finishCancelVote;

  /// Room: small chip with the finish votes so far, e.g. 2/3 to finish. Keep it short.
  ///
  /// In en, this message translates to:
  /// **'{votes}/{members} to finish'**
  String finishVoteProgress(int votes, int members);

  /// Room: screen reader label of the finish votes chip.
  ///
  /// In en, this message translates to:
  /// **'{votes} of {members} members voted to finish the board'**
  String finishVoteProgressLabel(int votes, int members);

  /// Finish vote dialog: title.
  ///
  /// In en, this message translates to:
  /// **'Finish this board?'**
  String get finishConfirmTitle;

  /// Finish vote dialog: message.
  ///
  /// In en, this message translates to:
  /// **'The board finishes when more than half of its members vote. After that, nobody can draw on it.'**
  String get finishConfirmMessage;

  /// Finish vote dialog: confirm button.
  ///
  /// In en, this message translates to:
  /// **'Vote'**
  String get finishConfirm;

  /// Dialog before voting to finish when there are unsaved strokes: title.
  ///
  /// In en, this message translates to:
  /// **'Save your drawing first'**
  String get finishSaveFirstTitle;

  /// Dialog before voting to finish when there are unsaved strokes: message.
  ///
  /// In en, this message translates to:
  /// **'Unsaved strokes are lost when the board finishes.'**
  String get finishSaveFirstMessage;

  /// Dialog before voting to finish: saves the strokes, then asks for the vote.
  ///
  /// In en, this message translates to:
  /// **'Save and continue'**
  String get finishSaveAndContinue;

  /// Room: confirmation after voting to finish.
  ///
  /// In en, this message translates to:
  /// **'Your vote is in.'**
  String get finishVoteRecorded;

  /// Room: confirmation after taking back the finish vote.
  ///
  /// In en, this message translates to:
  /// **'Your vote was withdrawn.'**
  String get finishVoteWithdrawn;

  /// Room: banner over the canvas of a finished board (read-only).
  ///
  /// In en, this message translates to:
  /// **'This board has finished'**
  String get boardFinishedBanner;

  /// Dialog shown when the board finishes while the room is open: title.
  ///
  /// In en, this message translates to:
  /// **'Board finished!'**
  String get boardFinishedTitle;

  /// Dialog shown when the board finishes: message.
  ///
  /// In en, this message translates to:
  /// **'Great teamwork. You\'ll find it under Finished boards in your profile.'**
  String get boardFinishedMessage;

  /// Dialog shown when the board finishes: closes it to look at the drawing.
  ///
  /// In en, this message translates to:
  /// **'View drawing'**
  String get boardFinishedView;

  /// Room: small indicator while the live connection is being restored. Drawing still works.
  ///
  /// In en, this message translates to:
  /// **'Reconnecting…'**
  String get liveReconnecting;

  /// Room members row: screen reader label of a member who is in the room now.
  ///
  /// In en, this message translates to:
  /// **'{name}, in the room'**
  String memberOnlineLabel(String name);

  /// Room members row: screen reader label of a member who is not in the room now.
  ///
  /// In en, this message translates to:
  /// **'{name}, not in the room'**
  String memberOfflineLabel(String name);

  /// Profile: section listing the user's finished boards.
  ///
  /// In en, this message translates to:
  /// **'Finished boards'**
  String get finishedBoardsTitle;

  /// Profile: finished boards section when there are none.
  ///
  /// In en, this message translates to:
  /// **'Boards you finish with friends will show up here.'**
  String get finishedBoardsEmpty;

  /// Profile: loading finished boards failed.
  ///
  /// In en, this message translates to:
  /// **'Couldn\'t load your finished boards.'**
  String get finishedBoardsError;

  /// Profile: screen reader label while finished boards load.
  ///
  /// In en, this message translates to:
  /// **'Loading finished boards'**
  String get finishedBoardsLoading;

  /// Profile: button that loads more finished boards.
  ///
  /// In en, this message translates to:
  /// **'Show more'**
  String get finishedBoardsMore;

  /// Profile: when a board finished.
  ///
  /// In en, this message translates to:
  /// **'Finished {date}'**
  String finishedOn(DateTime date);

  /// Home: card opening the local practice canvas.
  ///
  /// In en, this message translates to:
  /// **'Practice canvas'**
  String get practiceCardTitle;

  /// Home: practice canvas card subtitle.
  ///
  /// In en, this message translates to:
  /// **'Try drawing on your own'**
  String get practiceCardSubtitle;

  /// Practice canvas: top bar title.
  ///
  /// In en, this message translates to:
  /// **'Practice canvas'**
  String get practiceScreenTitle;

  /// Practice canvas: banner inviting guests to sign up.
  ///
  /// In en, this message translates to:
  /// **'Like it? Sign up to draw with friends'**
  String get practiceGuestBanner;

  /// Practice canvas: sign-up button in the guest banner.
  ///
  /// In en, this message translates to:
  /// **'Sign up'**
  String get practiceSignUp;

  /// Practice canvas: clear the drawing.
  ///
  /// In en, this message translates to:
  /// **'Clear'**
  String get practiceClear;

  /// Practice canvas: clear confirmation title.
  ///
  /// In en, this message translates to:
  /// **'Clear the canvas?'**
  String get practiceClearTitle;

  /// Practice canvas: clear confirmation message.
  ///
  /// In en, this message translates to:
  /// **'Everything you drew here will be erased.'**
  String get practiceClearMessage;

  /// Practice canvas: leave confirmation title.
  ///
  /// In en, this message translates to:
  /// **'Leave the practice canvas?'**
  String get practiceLeaveTitle;

  /// Practice canvas: leave confirmation message.
  ///
  /// In en, this message translates to:
  /// **'Your drawing will be cleared.'**
  String get practiceLeaveMessage;

  /// Practice canvas: confirm leaving.
  ///
  /// In en, this message translates to:
  /// **'Leave'**
  String get practiceLeaveConfirm;

  /// Tooltip of the close button on full-screen tasks.
  ///
  /// In en, this message translates to:
  /// **'Close'**
  String get closeScreen;

  /// Room menu: replay the first-time tips.
  ///
  /// In en, this message translates to:
  /// **'Show tips'**
  String get tipsShow;

  /// Room tips: next step.
  ///
  /// In en, this message translates to:
  /// **'Next'**
  String get tipsNext;

  /// Room tips: skip all steps.
  ///
  /// In en, this message translates to:
  /// **'Skip'**
  String get tipsSkip;

  /// Room tips: close after the last step.
  ///
  /// In en, this message translates to:
  /// **'Got it'**
  String get tipsDone;

  /// Room tips: step counter for screen readers.
  ///
  /// In en, this message translates to:
  /// **'Tip {step} of {total}'**
  String tipsStepOf(int step, int total);

  /// Room tips: the board code chip.
  ///
  /// In en, this message translates to:
  /// **'Share the code to invite your friends'**
  String get tipRoomCode;

  /// Room tips: the drawing toolbar.
  ///
  /// In en, this message translates to:
  /// **'Pick your tool and color, then draw'**
  String get tipToolbar;

  /// Room tips: the save button.
  ///
  /// In en, this message translates to:
  /// **'Save your drawing to keep it on the board. Anything unsaved stays a draft.'**
  String get tipSave;

  /// Room tips: the room menu.
  ///
  /// In en, this message translates to:
  /// **'Vote here to finish the board together'**
  String get tipMenu;

  /// Voice: panel title and voice bar label.
  ///
  /// In en, this message translates to:
  /// **'Voice'**
  String get voiceTitle;

  /// Room: note in public rooms, where there is no voice.
  ///
  /// In en, this message translates to:
  /// **'Voice is available in private rooms only'**
  String get voicePublicNote;

  /// Room: button joining the voice chat.
  ///
  /// In en, this message translates to:
  /// **'Join voice'**
  String get voiceJoin;

  /// Room: voice bar while connecting.
  ///
  /// In en, this message translates to:
  /// **'Joining voice…'**
  String get voiceJoining;

  /// Voice: button leaving the voice chat.
  ///
  /// In en, this message translates to:
  /// **'Leave voice'**
  String get voiceLeave;

  /// Voice: button turning the microphone on.
  ///
  /// In en, this message translates to:
  /// **'Turn on microphone'**
  String get voiceMicTurnOn;

  /// Voice: button turning the microphone off.
  ///
  /// In en, this message translates to:
  /// **'Turn off microphone'**
  String get voiceMicTurnOff;

  /// Voice: button muting all incoming voices on this device.
  ///
  /// In en, this message translates to:
  /// **'Mute all voices'**
  String get voiceDeafen;

  /// Voice: button unmuting incoming voices.
  ///
  /// In en, this message translates to:
  /// **'Unmute voices'**
  String get voiceUndeafen;

  /// Voice: opens the voice panel (accessibility label).
  ///
  /// In en, this message translates to:
  /// **'Voice settings'**
  String get voiceOpenPanel;

  /// Voice: shown while the voice connection is restored.
  ///
  /// In en, this message translates to:
  /// **'Reconnecting voice…'**
  String get voiceReconnecting;

  /// Voice: voice was left after the app stayed in the background.
  ///
  /// In en, this message translates to:
  /// **'Voice paused while you were away'**
  String get voiceDropped;

  /// Voice: button joining the voice chat again.
  ///
  /// In en, this message translates to:
  /// **'Rejoin voice'**
  String get voiceRejoin;

  /// Voice panel: the member is speaking.
  ///
  /// In en, this message translates to:
  /// **'Speaking'**
  String get voiceSpeaking;

  /// Voice panel: the member's microphone is on.
  ///
  /// In en, this message translates to:
  /// **'Mic on'**
  String get voiceMicOn;

  /// Voice panel: the member's microphone is off.
  ///
  /// In en, this message translates to:
  /// **'Mic off'**
  String get voiceMicOff;

  /// Voice panel: the user muted this member locally.
  ///
  /// In en, this message translates to:
  /// **'Muted for you'**
  String get voiceMutedForYou;

  /// Voice panel: note at the bottom.
  ///
  /// In en, this message translates to:
  /// **'Muting and volume changes only affect you'**
  String get voiceLocalNote;

  /// Dialog title after the microphone permission was denied.
  ///
  /// In en, this message translates to:
  /// **'Microphone access needed'**
  String get voicePermissionTitle;

  /// Dialog message after the microphone permission was denied.
  ///
  /// In en, this message translates to:
  /// **'To talk with your friends, allow Doodle Rooms to use the microphone in your device settings. You can still listen without it.'**
  String get voicePermissionMessage;

  /// Dialog button opening the app settings.
  ///
  /// In en, this message translates to:
  /// **'Open settings'**
  String get voiceOpenSettings;

  /// Dialog button closing the microphone permission dialog.
  ///
  /// In en, this message translates to:
  /// **'Not now'**
  String get voiceNotNow;

  /// Voice error: session expired.
  ///
  /// In en, this message translates to:
  /// **'Sign in again to use voice.'**
  String get voiceFailureNotAuthenticated;

  /// Voice error: not a member.
  ///
  /// In en, this message translates to:
  /// **'You\'re no longer a member of this board.'**
  String get voiceFailureNotAMember;

  /// Voice error: board closed.
  ///
  /// In en, this message translates to:
  /// **'This board has closed.'**
  String get voiceFailureBoardClosed;

  /// Voice error: rate limited.
  ///
  /// In en, this message translates to:
  /// **'Too many attempts. Wait a minute and try again.'**
  String get voiceFailureRateLimited;

  /// Voice error: no connection.
  ///
  /// In en, this message translates to:
  /// **'Couldn\'t connect. Check your internet and try again.'**
  String get voiceFailureNetwork;

  /// Voice error: anything else.
  ///
  /// In en, this message translates to:
  /// **'Voice isn\'t available right now. Try again.'**
  String get voiceFailureUnknown;

  /// Voice bar and panel: how many people are in the voice chat.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =0{No one in voice} =1{1 in voice} other{{count} in voice}}'**
  String voiceInCount(int count);

  /// Voice panel: the user's own row.
  ///
  /// In en, this message translates to:
  /// **'{name} (you)'**
  String voiceYou(String name);

  /// Voice panel: accessibility label of a member's volume slider.
  ///
  /// In en, this message translates to:
  /// **'Volume of {name}'**
  String voiceVolumeOf(String name);

  /// Voice panel: mute a member locally.
  ///
  /// In en, this message translates to:
  /// **'Mute {name} for you'**
  String voiceMuteMember(String name);

  /// Voice panel: unmute a member locally.
  ///
  /// In en, this message translates to:
  /// **'Unmute {name}'**
  String voiceUnmuteMember(String name);

  /// Accessibility label of a member avatar while they speak.
  ///
  /// In en, this message translates to:
  /// **'{name}, speaking'**
  String memberSpeakingLabel(String name);

  /// Create board: replaces the privacy choice for scrapbooks.
  ///
  /// In en, this message translates to:
  /// **'Scrapbooks are always private: only people with the code can join.'**
  String get visibilityScrapbookNote;

  /// Account deletion: what happens to published drawings.
  ///
  /// In en, this message translates to:
  /// **'Drawings you published: they are withdrawn from the community'**
  String get deleteAccountGonePosts;

  /// Account deletion: what gets deleted.
  ///
  /// In en, this message translates to:
  /// **'Photos you added to scrapbooks'**
  String get deleteAccountGonePhotos;

  /// Scrapbook: mode in which fingers draw.
  ///
  /// In en, this message translates to:
  /// **'Draw'**
  String get scrapbookModeDraw;

  /// Scrapbook: mode in which photos and notes are added and moved.
  ///
  /// In en, this message translates to:
  /// **'Photos & notes'**
  String get scrapbookModeArrange;

  /// Scrapbook: hint while nothing is selected.
  ///
  /// In en, this message translates to:
  /// **'Drag an item to move it. Use two fingers to resize or turn it.'**
  String get scrapbookHint;

  /// Scrapbook: items could not be loaded.
  ///
  /// In en, this message translates to:
  /// **'Couldn\'t load the photos and notes.'**
  String get scrapbookLoadFailed;

  /// Scrapbook: button that adds a photo from the gallery.
  ///
  /// In en, this message translates to:
  /// **'Gallery'**
  String get addFromGallery;

  /// Scrapbook: button that takes a photo.
  ///
  /// In en, this message translates to:
  /// **'Camera'**
  String get addFromCamera;

  /// Scrapbook: button that adds a text note.
  ///
  /// In en, this message translates to:
  /// **'Note'**
  String get addNote;

  /// Scrapbook: a picked photo is being resized.
  ///
  /// In en, this message translates to:
  /// **'Preparing the photo…'**
  String get photoPreparing;

  /// Scrapbook: the gallery or camera failed.
  ///
  /// In en, this message translates to:
  /// **'Couldn\'t open the photo. Try again.'**
  String get photoSourceFailed;

  /// Scrapbook: the picked file is not a readable image.
  ///
  /// In en, this message translates to:
  /// **'This file can\'t be used as a photo. Choose another one.'**
  String get photoUnreadable;

  /// Dialog title before the camera permission request.
  ///
  /// In en, this message translates to:
  /// **'Use the camera'**
  String get cameraRationaleTitle;

  /// Why the camera is needed, shown before the system asks.
  ///
  /// In en, this message translates to:
  /// **'The app needs the camera permission to take a photo for your board. The camera is used only when you choose to take a photo.'**
  String get cameraRationaleMessage;

  /// Button that goes on to the system camera permission dialog.
  ///
  /// In en, this message translates to:
  /// **'Continue'**
  String get cameraRationaleContinue;

  /// Message after the camera permission was denied.
  ///
  /// In en, this message translates to:
  /// **'Camera access was not allowed. You can pick a photo from the gallery instead.'**
  String get cameraDenied;

  /// Dialog title when the camera permission is denied for good.
  ///
  /// In en, this message translates to:
  /// **'Camera access is off'**
  String get cameraBlockedTitle;

  /// Dialog message when the camera permission is denied for good.
  ///
  /// In en, this message translates to:
  /// **'To take photos, allow the camera in the app settings.'**
  String get cameraBlockedMessage;

  /// Note editor title.
  ///
  /// In en, this message translates to:
  /// **'New note'**
  String get noteTitleNew;

  /// Note editor title and button of a selected note.
  ///
  /// In en, this message translates to:
  /// **'Edit note'**
  String get noteTitleEdit;

  /// Note editor: hint of the text field.
  ///
  /// In en, this message translates to:
  /// **'Write something…'**
  String get noteHint;

  /// Note text size.
  ///
  /// In en, this message translates to:
  /// **'Small'**
  String get noteSizeSmall;

  /// Note text size.
  ///
  /// In en, this message translates to:
  /// **'Medium'**
  String get noteSizeMedium;

  /// Note text size.
  ///
  /// In en, this message translates to:
  /// **'Large'**
  String get noteSizeLarge;

  /// Note editor: switch for the paper background.
  ///
  /// In en, this message translates to:
  /// **'Paper background'**
  String get notePaper;

  /// Note editor: adds the new note.
  ///
  /// In en, this message translates to:
  /// **'Add'**
  String get noteAdd;

  /// Note editor: saves the changed note.
  ///
  /// In en, this message translates to:
  /// **'Save'**
  String get noteSave;

  /// Scrapbook item action.
  ///
  /// In en, this message translates to:
  /// **'Bring to front'**
  String get itemToFront;

  /// Scrapbook item action.
  ///
  /// In en, this message translates to:
  /// **'Send to back'**
  String get itemToBack;

  /// Scrapbook item action.
  ///
  /// In en, this message translates to:
  /// **'Delete item'**
  String get itemDelete;

  /// Confirmation title.
  ///
  /// In en, this message translates to:
  /// **'Delete this item?'**
  String get itemDeleteTitle;

  /// Confirmation message.
  ///
  /// In en, this message translates to:
  /// **'It disappears from the board for everyone. This can\'t be undone.'**
  String get itemDeleteMessage;

  /// Confirms deleting an item.
  ///
  /// In en, this message translates to:
  /// **'Delete'**
  String get itemDeleteConfirm;

  /// Gives up on an item that could not be added.
  ///
  /// In en, this message translates to:
  /// **'Discard'**
  String get itemDiscard;

  /// A new item is being uploaded.
  ///
  /// In en, this message translates to:
  /// **'Adding…'**
  String get itemSaving;

  /// Shown when an item cannot be grabbed.
  ///
  /// In en, this message translates to:
  /// **'{name} is moving this item right now.'**
  String itemHeldBy(String name);

  /// Accessibility label of a photo whose author is unknown.
  ///
  /// In en, this message translates to:
  /// **'Photo'**
  String get itemPhoto;

  /// Accessibility label of a photo.
  ///
  /// In en, this message translates to:
  /// **'Photo by {name}'**
  String itemPhotoBy(String name);

  /// Accessibility label of a note.
  ///
  /// In en, this message translates to:
  /// **'Note: {text}'**
  String itemNote(String text);

  /// Leave dialog title while items are being added.
  ///
  /// In en, this message translates to:
  /// **'Still adding'**
  String get leaveAddingTitle;

  /// Leave dialog message while items are being added.
  ///
  /// In en, this message translates to:
  /// **'If you leave now, photos or notes that haven\'t finished uploading won\'t be added.'**
  String get leaveAddingMessage;

  /// Leaves although items are still being added.
  ///
  /// In en, this message translates to:
  /// **'Leave'**
  String get leaveAddingConfirm;

  /// Finished scrapbook: shares the board as a picture.
  ///
  /// In en, this message translates to:
  /// **'Share as image'**
  String get shareAsImage;

  /// Sharing the board as a picture failed.
  ///
  /// In en, this message translates to:
  /// **'Couldn\'t create the picture. Try again.'**
  String get shareAsImageFailed;

  /// Sharing as a picture needs every photo.
  ///
  /// In en, this message translates to:
  /// **'Some photos couldn\'t be loaded. Check your connection and try again.'**
  String get shareAsImageMissing;

  /// Error: too many items on a scrapbook.
  ///
  /// In en, this message translates to:
  /// **'This board is full: {max} items at most.'**
  String boardErrorItemLimit(int max);

  /// Error: too many images on a scrapbook.
  ///
  /// In en, this message translates to:
  /// **'This board has the most photos it can hold ({max}).'**
  String boardErrorImageLimit(int max);

  /// Error: the server refused an item.
  ///
  /// In en, this message translates to:
  /// **'This item couldn\'t be saved.'**
  String get boardErrorInvalidItem;

  /// Error: an item does not exist any more.
  ///
  /// In en, this message translates to:
  /// **'This item was deleted.'**
  String get boardErrorItemGone;

  /// Error: not allowed to change an item.
  ///
  /// In en, this message translates to:
  /// **'Only the person who added this item can change it.'**
  String get boardErrorNotItemAuthor;

  /// Error: the photo upload was refused.
  ///
  /// In en, this message translates to:
  /// **'Couldn\'t upload the photo. Try again.'**
  String get boardErrorUploadRefused;

  /// Challenge: label over the choice of mode.
  ///
  /// In en, this message translates to:
  /// **'How do you want to play?'**
  String get challengeModeLabel;

  /// Challenge mode: everyone draws together.
  ///
  /// In en, this message translates to:
  /// **'Team'**
  String get challengeModeTeam;

  /// Explains the team mode.
  ///
  /// In en, this message translates to:
  /// **'Everyone draws the idea together on one canvas.'**
  String get challengeModeTeamHint;

  /// Challenge mode: everyone draws alone.
  ///
  /// In en, this message translates to:
  /// **'Versus'**
  String get challengeModeVersus;

  /// Explains the versus mode.
  ///
  /// In en, this message translates to:
  /// **'Everyone draws the idea alone. Then you reveal the drawings and give badges.'**
  String get challengeModeVersusHint;

  /// Challenge: label over the choice of minutes.
  ///
  /// In en, this message translates to:
  /// **'Time per round'**
  String get challengeTimeLabel;

  /// Challenge: minutes of a round.
  ///
  /// In en, this message translates to:
  /// **'{minutes} min'**
  String challengeMinutes(int minutes);

  /// Challenge: number of a round.
  ///
  /// In en, this message translates to:
  /// **'Round {number}'**
  String challengeRound(int number);

  /// Challenge: title while ideas are picked.
  ///
  /// In en, this message translates to:
  /// **'What shall we draw?'**
  String get challengePickTitle;

  /// Mood of an idea.
  ///
  /// In en, this message translates to:
  /// **'Cute & eerie'**
  String get moodEerie;

  /// Mood of an idea.
  ///
  /// In en, this message translates to:
  /// **'Cozy forest'**
  String get moodCozy;

  /// Mood of an idea.
  ///
  /// In en, this message translates to:
  /// **'Quiet nostalgia'**
  String get moodNostalgic;

  /// Mood of an idea: with a twist.
  ///
  /// In en, this message translates to:
  /// **'Challenge'**
  String get moodTwist;

  /// Tag of an idea a member wrote.
  ///
  /// In en, this message translates to:
  /// **'Own idea'**
  String get challengeOwnIdeaTag;

  /// Who added an idea.
  ///
  /// In en, this message translates to:
  /// **'Added by {name}'**
  String challengeAddedBy(String name);

  /// Challenge: button that opens adding an idea.
  ///
  /// In en, this message translates to:
  /// **'Change idea by vote'**
  String get challengeChangeIdea;

  /// Votes for an idea.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =0{No votes yet} =1{1 vote} other{{count} votes}}'**
  String challengeVotes(int count);

  /// Button: votes for an idea.
  ///
  /// In en, this message translates to:
  /// **'Vote'**
  String get challengeVote;

  /// Marks the idea the user voted for.
  ///
  /// In en, this message translates to:
  /// **'Your vote'**
  String get challengeVoted;

  /// How the idea is chosen.
  ///
  /// In en, this message translates to:
  /// **'The idea with the most votes wins. With a tie, the one added first.'**
  String get challengeTieNote;

  /// No more ideas can be added.
  ///
  /// In en, this message translates to:
  /// **'This round has {max} ideas, the most it can have.'**
  String challengeIdeasFull(int max);

  /// Title of the sheet for adding an idea.
  ///
  /// In en, this message translates to:
  /// **'Add an idea to vote for'**
  String get challengeAddIdeaTitle;

  /// Random card of any mood.
  ///
  /// In en, this message translates to:
  /// **'Any mood'**
  String get challengeAnyMood;

  /// Button: adds a random idea.
  ///
  /// In en, this message translates to:
  /// **'Draw a random card'**
  String get challengeDrawCard;

  /// Label over the field for an own idea.
  ///
  /// In en, this message translates to:
  /// **'Or write your own idea'**
  String get challengeWriteIdea;

  /// Hint in the field for an own idea.
  ///
  /// In en, this message translates to:
  /// **'e.g. A cat playing the piano'**
  String get challengeIdeaHint;

  /// Button: adds the own idea.
  ///
  /// In en, this message translates to:
  /// **'Add my idea'**
  String get challengeAddIdea;

  /// The round has no ideas.
  ///
  /// In en, this message translates to:
  /// **'There is no idea yet. Add one to start.'**
  String get challengeNoIdeas;

  /// Button: marks the user ready.
  ///
  /// In en, this message translates to:
  /// **'I\'m ready'**
  String get challengeReady;

  /// Button: takes being ready back.
  ///
  /// In en, this message translates to:
  /// **'Not ready yet'**
  String get challengeNotReady;

  /// How many members are ready.
  ///
  /// In en, this message translates to:
  /// **'{ready} of {members} ready'**
  String challengeReadyCount(int ready, int members);

  /// Admin button: starts the round.
  ///
  /// In en, this message translates to:
  /// **'Start now'**
  String get challengeStart;

  /// When the round starts.
  ///
  /// In en, this message translates to:
  /// **'The round starts when everyone is ready.'**
  String get challengeStartsWhenReady;

  /// A single member cannot start.
  ///
  /// In en, this message translates to:
  /// **'A round needs at least 2 members. Share the code to invite someone.'**
  String get challengeNeedsMembers;

  /// Admin: mode and time of the round.
  ///
  /// In en, this message translates to:
  /// **'Round settings'**
  String get challengeSettings;

  /// Button: saves the settings of the round.
  ///
  /// In en, this message translates to:
  /// **'Save settings'**
  String get challengeSettingsSave;

  /// Note in the settings of the round.
  ///
  /// In en, this message translates to:
  /// **'After a change everyone confirms again that they are ready.'**
  String get challengeSettingsNote;

  /// Countdown for screen readers.
  ///
  /// In en, this message translates to:
  /// **'Time left: {minutes} min {seconds} s'**
  String challengeTimeLeftLabel(int minutes, int seconds);

  /// Announced a minute before the end.
  ///
  /// In en, this message translates to:
  /// **'One minute left'**
  String get challengeOneMinuteLeft;

  /// Announced 10 seconds before the end.
  ///
  /// In en, this message translates to:
  /// **'10 seconds left'**
  String get challengeTenSecondsLeft;

  /// The time of the round is over.
  ///
  /// In en, this message translates to:
  /// **'Time\'s up!'**
  String get challengeTimeOver;

  /// Shown for the moment between the end and the reveal.
  ///
  /// In en, this message translates to:
  /// **'Saving the last strokes…'**
  String get challengeTimeOverMessage;

  /// Button: votes for more time.
  ///
  /// In en, this message translates to:
  /// **'+{minutes} min'**
  String challengeMoreTime(int minutes);

  /// Screen reader label of the button for more time.
  ///
  /// In en, this message translates to:
  /// **'Vote for {minutes} more minutes. {votes} of {members} voted.'**
  String challengeMoreTimeLabel(int minutes, int votes, int members);

  /// The vote for more time passed.
  ///
  /// In en, this message translates to:
  /// **'{minutes} more minutes!'**
  String challengeMoreTimeAdded(int minutes);

  /// Versus mode: who is drawing right now.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{{names} is drawing…} other{{names} are drawing…}}'**
  String challengeDrawingNow(int count, String names);

  /// Versus mode: shown while drawing.
  ///
  /// In en, this message translates to:
  /// **'Nobody sees your drawing before the reveal.'**
  String get challengeSecret;

  /// Title of the reveal in team mode.
  ///
  /// In en, this message translates to:
  /// **'Look what you made!'**
  String get challengeRevealTeam;

  /// Title of the reveal in versus mode.
  ///
  /// In en, this message translates to:
  /// **'The big reveal!'**
  String get challengeRevealVersus;

  /// The drawings of a round did not load.
  ///
  /// In en, this message translates to:
  /// **'Couldn\'t load the drawings.'**
  String get challengeArtError;

  /// A round without drawings.
  ///
  /// In en, this message translates to:
  /// **'Nobody drew anything this time.'**
  String get challengeNoDrawings;

  /// Label of the user's own drawing.
  ///
  /// In en, this message translates to:
  /// **'Your drawing'**
  String get challengeYourDrawing;

  /// Label of a drawing.
  ///
  /// In en, this message translates to:
  /// **'{name}\'s drawing'**
  String challengeDrawingOf(String name);

  /// Label of the drawing of a team round.
  ///
  /// In en, this message translates to:
  /// **'Everyone\'s drawing'**
  String get challengeTeamDrawing;

  /// Name of someone who left the board.
  ///
  /// In en, this message translates to:
  /// **'Former member'**
  String get formerMember;

  /// Badge.
  ///
  /// In en, this message translates to:
  /// **'Most creative'**
  String get badgeCreative;

  /// Badge.
  ///
  /// In en, this message translates to:
  /// **'Best colors'**
  String get badgeColors;

  /// Badge.
  ///
  /// In en, this message translates to:
  /// **'Made me laugh'**
  String get badgeFunny;

  /// Badge.
  ///
  /// In en, this message translates to:
  /// **'Closest to the idea'**
  String get badgeClosest;

  /// How badges work.
  ///
  /// In en, this message translates to:
  /// **'Give each badge once, to any drawing but your own. It stays there.'**
  String get challengeBadgesHint;

  /// Button: opens the badges for a drawing.
  ///
  /// In en, this message translates to:
  /// **'Give a badge'**
  String get challengeGiveBadge;

  /// Title of the sheet with the badges.
  ///
  /// In en, this message translates to:
  /// **'A badge for {name}'**
  String challengeGiveBadgeTitle(String name);

  /// State of a badge.
  ///
  /// In en, this message translates to:
  /// **'You gave it to this drawing'**
  String get challengeBadgeHere;

  /// State of a badge.
  ///
  /// In en, this message translates to:
  /// **'You gave it to another drawing'**
  String get challengeBadgeElsewhere;

  /// Admin button: opens the next round.
  ///
  /// In en, this message translates to:
  /// **'New round'**
  String get challengeNewRound;

  /// Button in the sheet for a new round.
  ///
  /// In en, this message translates to:
  /// **'Open round {number}'**
  String challengeNewRoundOpen(int number);

  /// Shown to members after the reveal.
  ///
  /// In en, this message translates to:
  /// **'An admin can open the next round.'**
  String get challengeWaitAdmin;

  /// The board played all its rounds.
  ///
  /// In en, this message translates to:
  /// **'That was the last round: a board has {max} at most.'**
  String challengeLastRound(int max);

  /// Menu entry and title: rounds played so far.
  ///
  /// In en, this message translates to:
  /// **'All rounds'**
  String get challengeRounds;

  /// No round was drawn yet.
  ///
  /// In en, this message translates to:
  /// **'No rounds yet. They show up here after their reveal.'**
  String get challengeRoundsEmpty;

  /// The rounds did not load.
  ///
  /// In en, this message translates to:
  /// **'Couldn\'t load the rounds'**
  String get challengeRoundsError;

  /// The current round did not load.
  ///
  /// In en, this message translates to:
  /// **'Couldn\'t load the challenge'**
  String get challengeLoadError;

  /// Challenge tips: the idea card.
  ///
  /// In en, this message translates to:
  /// **'This is the idea you\'ll draw. The one with the most votes wins'**
  String get tipChallengeIdea;

  /// Challenge tips: adding an idea.
  ///
  /// In en, this message translates to:
  /// **'Want something else? Add an idea and vote for it'**
  String get tipChallengeChange;

  /// Challenge tips: the ready button.
  ///
  /// In en, this message translates to:
  /// **'Tap here when you\'re ready. The clock starts once everyone is'**
  String get tipChallengeReady;

  /// Challenge tips: the room menu.
  ///
  /// In en, this message translates to:
  /// **'Earlier rounds are in here, and so is the vote to finish the board'**
  String get tipChallengeMenu;

  /// Board error: the round is in another phase.
  ///
  /// In en, this message translates to:
  /// **'The round has moved on. This is how it stands now.'**
  String get boardErrorRoundMoved;

  /// Board error: strokes saved after the end of the round.
  ///
  /// In en, this message translates to:
  /// **'Your last strokes didn\'t arrive in time.'**
  String get boardErrorRoundTimeOver;

  /// Board error: no random idea left.
  ///
  /// In en, this message translates to:
  /// **'No ideas left here. Try another mood.'**
  String get boardErrorNoPrompt;

  /// Board error: the own idea was refused.
  ///
  /// In en, this message translates to:
  /// **'This idea can\'t be used. Write up to {max} characters.'**
  String boardErrorInvalidIdea(int max);

  /// Board error: no more time possible.
  ///
  /// In en, this message translates to:
  /// **'You can ask for more time once per round, in its last 2 minutes.'**
  String get boardErrorExtension;

  /// Board error: each badge once per round.
  ///
  /// In en, this message translates to:
  /// **'You already gave this badge to another drawing.'**
  String get boardErrorBadgeGiven;

  /// Tab of the community: newest posts.
  ///
  /// In en, this message translates to:
  /// **'Newest'**
  String get communityNewest;

  /// Tab of the community: most reactions in 7 days.
  ///
  /// In en, this message translates to:
  /// **'Top this week'**
  String get communityTop;

  /// Title: no posts at all.
  ///
  /// In en, this message translates to:
  /// **'Nothing here yet'**
  String get communityEmptyNewest;

  /// Message: no posts at all.
  ///
  /// In en, this message translates to:
  /// **'Finish a board or a challenge round, then publish it for everyone to see.'**
  String get communityEmptyNewestMessage;

  /// Title: no post got a reaction this week.
  ///
  /// In en, this message translates to:
  /// **'No favourites this week yet'**
  String get communityEmptyTop;

  /// Message: no post got a reaction this week.
  ///
  /// In en, this message translates to:
  /// **'React to a drawing you like and it will show up here.'**
  String get communityEmptyTopMessage;

  /// Title: a list of posts did not load.
  ///
  /// In en, this message translates to:
  /// **'Couldn\'t load the drawings'**
  String get communityError;

  /// Read by screen readers while posts load.
  ///
  /// In en, this message translates to:
  /// **'Loading the drawings'**
  String get communityLoading;

  /// Button and title: posts the user has a part in.
  ///
  /// In en, this message translates to:
  /// **'My posts'**
  String get communityMyPosts;

  /// Title: the user has no part in any post.
  ///
  /// In en, this message translates to:
  /// **'No posts of yours yet'**
  String get communityMyPostsEmpty;

  /// Message: the user has no part in any post.
  ///
  /// In en, this message translates to:
  /// **'Boards and drawings you had a part in show up here once they are published.'**
  String get communityMyPostsEmptyMessage;

  /// Kind of a post: a finished free board.
  ///
  /// In en, this message translates to:
  /// **'Shared board'**
  String get communityKindBoard;

  /// Kind of a post: the drawing of a team round.
  ///
  /// In en, this message translates to:
  /// **'Team drawing'**
  String get communityKindTeam;

  /// Kind of a post: one drawing of a versus round.
  ///
  /// In en, this message translates to:
  /// **'Versus drawing'**
  String get communityKindVersus;

  /// Who drew a post.
  ///
  /// In en, this message translates to:
  /// **'By {names}'**
  String communityBy(String names);

  /// Between the names of the artists.
  ///
  /// In en, this message translates to:
  /// **', '**
  String get communityArtistSeparator;

  /// Artists of a post who do not show their name.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{Another artist} other{{count} other artists}}'**
  String communityOtherArtists(int count);

  /// Semantic label of a post in a list.
  ///
  /// In en, this message translates to:
  /// **'{kind}. {artists}'**
  String communityPostLabel(String kind, String artists);

  /// Tooltip of the menu of a post.
  ///
  /// In en, this message translates to:
  /// **'More options'**
  String get communityPostMenu;

  /// Semantic label: all reactions of a post.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =0{No reactions yet} =1{1 reaction} other{{count} reactions}}'**
  String communityReactionsTotal(int count);

  /// Reaction.
  ///
  /// In en, this message translates to:
  /// **'Love it'**
  String get reactionLove;

  /// Reaction.
  ///
  /// In en, this message translates to:
  /// **'Creative'**
  String get reactionCreative;

  /// Reaction.
  ///
  /// In en, this message translates to:
  /// **'Funny'**
  String get reactionFunny;

  /// Reaction.
  ///
  /// In en, this message translates to:
  /// **'Cute'**
  String get reactionCute;

  /// Menu entry: hides a post for this user only.
  ///
  /// In en, this message translates to:
  /// **'Hide for me'**
  String get communityHide;

  /// After hiding a post.
  ///
  /// In en, this message translates to:
  /// **'Hidden. You won\'t see it again.'**
  String get communityHidden;

  /// Menu entry and button: reports a post.
  ///
  /// In en, this message translates to:
  /// **'Report'**
  String get communityReport;

  /// Title of the report sheet.
  ///
  /// In en, this message translates to:
  /// **'What\'s wrong with it?'**
  String get communityReportTitle;

  /// Under the title of the report sheet.
  ///
  /// In en, this message translates to:
  /// **'The artists won\'t know who reported it. You won\'t see this post again.'**
  String get communityReportNote;

  /// Reason of a report.
  ///
  /// In en, this message translates to:
  /// **'Inappropriate content'**
  String get reportInappropriate;

  /// Reason of a report.
  ///
  /// In en, this message translates to:
  /// **'Hateful or bullying'**
  String get reportHateful;

  /// Reason of a report.
  ///
  /// In en, this message translates to:
  /// **'Shows personal information'**
  String get reportPersonalInfo;

  /// Reason of a report.
  ///
  /// In en, this message translates to:
  /// **'Spam'**
  String get reportSpam;

  /// Reason of a report.
  ///
  /// In en, this message translates to:
  /// **'Something else'**
  String get reportOther;

  /// Button of the report sheet.
  ///
  /// In en, this message translates to:
  /// **'Send report'**
  String get communityReportSend;

  /// After reporting a post.
  ///
  /// In en, this message translates to:
  /// **'Thanks, we\'ll look into it.'**
  String get communityReported;

  /// Link to the rules on the website.
  ///
  /// In en, this message translates to:
  /// **'Community rules'**
  String get communityRules;

  /// The link to the rules did not open; the address follows.
  ///
  /// In en, this message translates to:
  /// **'Couldn\'t open the browser. The rules are here:'**
  String get communityRulesFailed;

  /// Button: opens the publish sheet.
  ///
  /// In en, this message translates to:
  /// **'Publish to the community'**
  String get communityPublish;

  /// Title of the publish sheet.
  ///
  /// In en, this message translates to:
  /// **'Publish to the community?'**
  String get communityPublishTitle;

  /// Publish sheet: what becomes public.
  ///
  /// In en, this message translates to:
  /// **'Everyone can see the drawing, even without an account. The board\'s code stays private.'**
  String get communityPublishWhat;

  /// Label of the field for the title of a post.
  ///
  /// In en, this message translates to:
  /// **'Title of the drawing'**
  String get communityTitleLabel;

  /// Publish sheet: below the title field.
  ///
  /// In en, this message translates to:
  /// **'Everybody in the community sees it. You can leave it empty.'**
  String get communityTitleNote;

  /// Tooltip of the button that empties the title field.
  ///
  /// In en, this message translates to:
  /// **'Clear title'**
  String get communityTitleClear;

  /// Button on an own post without a title, and the title of its sheet.
  ///
  /// In en, this message translates to:
  /// **'Add a title'**
  String get communityTitleAdd;

  /// Sheet that adds a title to a post.
  ///
  /// In en, this message translates to:
  /// **'Everybody in the community sees it. It can\'t be changed afterwards.'**
  String get communityTitleAddNote;

  /// Button that adds the title to a post.
  ///
  /// In en, this message translates to:
  /// **'Save'**
  String get communityTitleSave;

  /// Publish sheet: about the other members.
  ///
  /// In en, this message translates to:
  /// **'Everyone who took part is told, and appears as “Another artist” unless they choose to show their own name.'**
  String get communityPublishOthers;

  /// Publish sheet: withdrawing a shared work.
  ///
  /// In en, this message translates to:
  /// **'Any of you can withdraw it at any time. After that it can\'t be published again.'**
  String get communityPublishWithdrawTeam;

  /// Publish sheet: withdrawing one's own drawing.
  ///
  /// In en, this message translates to:
  /// **'You can withdraw it at any time. After that it can\'t be published again.'**
  String get communityPublishWithdrawOwn;

  /// Switch: shows the user's display name on a post.
  ///
  /// In en, this message translates to:
  /// **'Show my name'**
  String get communityShowMyName;

  /// Under the switch: how the user appears.
  ///
  /// In en, this message translates to:
  /// **'You appear as “{name}”'**
  String communityShownAs(String name);

  /// Name of an artist who does not show theirs.
  ///
  /// In en, this message translates to:
  /// **'Another artist'**
  String get communityAnotherArtist;

  /// Button of the publish sheet.
  ///
  /// In en, this message translates to:
  /// **'Publish'**
  String get communityPublishConfirm;

  /// State of a work.
  ///
  /// In en, this message translates to:
  /// **'In the community'**
  String get communityStatusPublished;

  /// State of a work: it was reported.
  ///
  /// In en, this message translates to:
  /// **'Hidden until it\'s reviewed'**
  String get communityStatusHidden;

  /// State of a work: a moderator took it down.
  ///
  /// In en, this message translates to:
  /// **'Removed by moderation'**
  String get communityStatusRemoved;

  /// State of a work: one of its artists withdrew it.
  ///
  /// In en, this message translates to:
  /// **'Withdrawn'**
  String get communityStatusWithdrawn;

  /// Button: takes a post back for good.
  ///
  /// In en, this message translates to:
  /// **'Withdraw'**
  String get communityWithdraw;

  /// Next to the withdraw button.
  ///
  /// In en, this message translates to:
  /// **'Withdrawing takes it off the community for good.'**
  String get communityWithdrawNote;

  /// Dialog before withdrawing a post.
  ///
  /// In en, this message translates to:
  /// **'Withdrawing is permanent: nobody can publish this work again. Withdraw?'**
  String get communityWithdrawConfirm;

  /// After withdrawing a post.
  ///
  /// In en, this message translates to:
  /// **'Withdrawn. No one else can see it there now.'**
  String get communityWithdrawn;

  /// A post that was withdrawn or hidden in the meantime.
  ///
  /// In en, this message translates to:
  /// **'This drawing is no longer in the community'**
  String get communityGone;

  /// Notice: another member published a shared work.
  ///
  /// In en, this message translates to:
  /// **'Your board was published to the community'**
  String get inboxPublished;

  /// Title: the inbox is empty.
  ///
  /// In en, this message translates to:
  /// **'No notifications yet'**
  String get inboxEmpty;

  /// Message: the inbox is empty.
  ///
  /// In en, this message translates to:
  /// **'We\'ll tell you here when someone publishes a board you drew on.'**
  String get inboxEmptyMessage;

  /// Title: the inbox did not load.
  ///
  /// In en, this message translates to:
  /// **'Couldn\'t load the notifications'**
  String get inboxError;

  /// Marks a notice the user has not seen yet.
  ///
  /// In en, this message translates to:
  /// **'New'**
  String get inboxNew;

  /// Community error.
  ///
  /// In en, this message translates to:
  /// **'This can\'t be published.'**
  String get communityErrorNotPublishable;

  /// Community error.
  ///
  /// In en, this message translates to:
  /// **'It can be published once it\'s finished.'**
  String get communityErrorNotFinished;

  /// Community error.
  ///
  /// In en, this message translates to:
  /// **'There\'s nothing drawn on it yet.'**
  String get communityErrorEmpty;

  /// Community error.
  ///
  /// In en, this message translates to:
  /// **'It\'s already in the community.'**
  String get communityErrorAlreadyPublished;

  /// Community error.
  ///
  /// In en, this message translates to:
  /// **'It was withdrawn, so it can\'t be published again.'**
  String get communityErrorWithdrawn;

  /// Community error: too many posts in 24 hours.
  ///
  /// In en, this message translates to:
  /// **'You can publish {max} a day. Try again in {hours, plural, =1{1 hour} other{{hours} hours}}.'**
  String communityErrorPublishLimit(int max, int hours);

  /// Community error: blocked by a moderator.
  ///
  /// In en, this message translates to:
  /// **'Publishing and reporting are paused for your account.'**
  String get communityErrorBanned;

  /// Community error.
  ///
  /// In en, this message translates to:
  /// **'This drawing is no longer in the community.'**
  String get communityErrorNotFound;

  /// Community error: the post has a title already, or can have none.
  ///
  /// In en, this message translates to:
  /// **'A title can\'t be added to this drawing any more.'**
  String get communityErrorTitle;

  /// Community error.
  ///
  /// In en, this message translates to:
  /// **'You have no part in this drawing.'**
  String get communityErrorNotCredited;

  /// Community error: reporting one's own post.
  ///
  /// In en, this message translates to:
  /// **'You have a part in it: you can withdraw it instead.'**
  String get communityErrorOwnPost;

  /// Community error.
  ///
  /// In en, this message translates to:
  /// **'You already reported this drawing.'**
  String get communityErrorAlreadyReported;

  /// Community error: too many reports in 24 hours.
  ///
  /// In en, this message translates to:
  /// **'You can report {max} a day. Try again in {hours, plural, =1{1 hour} other{{hours} hours}}.'**
  String communityErrorReportLimit(int max, int hours);

  /// Room: short message when a member left the board (or was removed).
  ///
  /// In en, this message translates to:
  /// **'{name} left'**
  String memberLeftBoard(String name);

  /// Hidden room diagnostics sheet (long-press the room code): title.
  ///
  /// In en, this message translates to:
  /// **'Connection diagnostics'**
  String get diagnosticsTitle;

  /// Diagnostics sheet: note under the title.
  ///
  /// In en, this message translates to:
  /// **'For testing. Shows counts and states only: no names, messages or keys.'**
  String get diagnosticsNote;

  /// Diagnostics sheet: state of the live channel.
  ///
  /// In en, this message translates to:
  /// **'Live channel'**
  String get diagnosticsChannel;

  /// Diagnostics sheet: how often the channel was joined, and how often a new one was opened.
  ///
  /// In en, this message translates to:
  /// **'Joins / new channels'**
  String get diagnosticsJoins;

  /// Diagnostics sheet: how often the live channel came back after it was lost, and what broke it the last few times.
  ///
  /// In en, this message translates to:
  /// **'Reconnections and why'**
  String get diagnosticsReconnects;

  /// Diagnostics sheet: the last connection error.
  ///
  /// In en, this message translates to:
  /// **'Last error'**
  String get diagnosticsLastError;

  /// Diagnostics sheet: messages sent, by type.
  ///
  /// In en, this message translates to:
  /// **'Sent'**
  String get diagnosticsSent;

  /// Diagnostics sheet: messages received, by type.
  ///
  /// In en, this message translates to:
  /// **'Received'**
  String get diagnosticsReceived;

  /// Diagnostics sheet: live messages per second sent and received over the last seconds, and the most in one second.
  ///
  /// In en, this message translates to:
  /// **'A second: sent / received (most)'**
  String get diagnosticsRate;

  /// Diagnostics sheet: estimate of all live messages per second of this room as the server counts them. 100 is the limit for all rooms together.
  ///
  /// In en, this message translates to:
  /// **'This room a second (the plan allows 100 for all rooms)'**
  String get diagnosticsRoomRate;

  /// Diagnostics sheet: strokes with points that never arrived, how often this device asked for missing strokes, and how often it sent some to others who asked.
  ///
  /// In en, this message translates to:
  /// **'Gaps / repairs asked for / answered'**
  String get diagnosticsRepairs;

  /// Diagnostics sheet: messages that arrived in a shape the app cannot read.
  ///
  /// In en, this message translates to:
  /// **'Unreadable messages'**
  String get diagnosticsUnreadable;

  /// Diagnostics sheet: when the last message arrived.
  ///
  /// In en, this message translates to:
  /// **'Last received'**
  String get diagnosticsLastReceived;

  /// Diagnostics sheet: which members presence shows in the room, as M1, M2… in the order of the members row.
  ///
  /// In en, this message translates to:
  /// **'In the room (presence)'**
  String get diagnosticsPresent;

  /// Diagnostics sheet: voice state.
  ///
  /// In en, this message translates to:
  /// **'Voice'**
  String get diagnosticsVoice;

  /// Diagnostics sheet: how often voice reconnected, and why it was last dropped.
  ///
  /// In en, this message translates to:
  /// **'Voice reconnects / last drop'**
  String get diagnosticsVoiceDrops;

  /// Diagnostics sheet: value when there is nothing (no error, nothing received).
  ///
  /// In en, this message translates to:
  /// **'none'**
  String get diagnosticsNone;

  /// Diagnostics sheet: time since something happened.
  ///
  /// In en, this message translates to:
  /// **'{seconds} s ago'**
  String diagnosticsSecondsAgo(int seconds);

  /// Diagnostics sheet: button that copies everything shown, to paste in a report.
  ///
  /// In en, this message translates to:
  /// **'Copy'**
  String get diagnosticsCopy;

  /// Diagnostics sheet: shown after copying.
  ///
  /// In en, this message translates to:
  /// **'Diagnostics copied'**
  String get diagnosticsCopied;

  /// Profile: button that opens the account screen.
  ///
  /// In en, this message translates to:
  /// **'Edit account'**
  String get accountEdit;

  /// Account screen: title.
  ///
  /// In en, this message translates to:
  /// **'Your account'**
  String get accountTitle;

  /// Account screen: button under the user's picture.
  ///
  /// In en, this message translates to:
  /// **'Change picture'**
  String get accountChangePicture;

  /// Account screen: the private details could not be loaded; a retry button follows.
  ///
  /// In en, this message translates to:
  /// **'Couldn\'t load your account details.'**
  String get accountLoadFailed;

  /// Account screens: shown instead of the email and password for accounts that only sign in with Google.
  ///
  /// In en, this message translates to:
  /// **'Your email and password are managed by Google.'**
  String get accountManagedByGoogle;

  /// Account screen: note under the date of birth.
  ///
  /// In en, this message translates to:
  /// **'Can\'t be changed. Never shown to others.'**
  String get accountBirthDateNote;

  /// Account screen: the new email that is not confirmed yet.
  ///
  /// In en, this message translates to:
  /// **'Waiting for confirmation: {email}'**
  String accountEmailPending(String email);

  /// Account screens: button that saves the change.
  ///
  /// In en, this message translates to:
  /// **'Save'**
  String get accountSave;

  /// Account screens: short message after saving.
  ///
  /// In en, this message translates to:
  /// **'Saved.'**
  String get accountSaved;

  /// Screen for changing the display name: title.
  ///
  /// In en, this message translates to:
  /// **'Display name'**
  String get displayNameTitle;

  /// Screen for changing the display name: subtitle.
  ///
  /// In en, this message translates to:
  /// **'You can change it whenever you like.'**
  String get displayNameMessage;

  /// Screen for changing the username: title.
  ///
  /// In en, this message translates to:
  /// **'Username'**
  String get usernameTitle;

  /// Screen for changing the username: subtitle.
  ///
  /// In en, this message translates to:
  /// **'You can change it once every 30 days. Your old username becomes available to others.'**
  String get usernameMessage;

  /// Shown while the username cannot be changed yet.
  ///
  /// In en, this message translates to:
  /// **'You can change it again on {date}.'**
  String usernameNextChange(String date);

  /// Error: the username was changed less than 30 days ago.
  ///
  /// In en, this message translates to:
  /// **'You can change your username once every 30 days.'**
  String get errorUsernameCooldown;

  /// Screen for changing the email: title.
  ///
  /// In en, this message translates to:
  /// **'Change email'**
  String get changeEmailTitle;

  /// Screen for changing the email: subtitle.
  ///
  /// In en, this message translates to:
  /// **'We\'ll send a code to your current email and another to the new one. Your email changes once you enter both.'**
  String get changeEmailMessage;

  /// Label of the current email.
  ///
  /// In en, this message translates to:
  /// **'Current email'**
  String get changeEmailCurrent;

  /// Label of the new email.
  ///
  /// In en, this message translates to:
  /// **'New email'**
  String get changeEmailNew;

  /// Button that sends the two codes.
  ///
  /// In en, this message translates to:
  /// **'Send codes'**
  String get changeEmailSend;

  /// Above the new email while it waits for confirmation.
  ///
  /// In en, this message translates to:
  /// **'New email, not confirmed yet:'**
  String get changeEmailPending;

  /// Explains the two code fields.
  ///
  /// In en, this message translates to:
  /// **'Enter the code from each of the two emails, in any order. If you already confirmed one, enter the other.'**
  String get changeEmailCodesMessage;

  /// Above a code field.
  ///
  /// In en, this message translates to:
  /// **'Code sent to {email}'**
  String changeEmailCodeFor(String email);

  /// In place of a code field whose code was accepted.
  ///
  /// In en, this message translates to:
  /// **'Confirmed'**
  String get changeEmailConfirmed;

  /// Short message after the first of the two codes was accepted.
  ///
  /// In en, this message translates to:
  /// **'Now enter the code from the other email.'**
  String get changeEmailOther;

  /// Short message after the email was changed.
  ///
  /// In en, this message translates to:
  /// **'Your email has been changed.'**
  String get changeEmailDone;

  /// Button that goes back to entering a new email.
  ///
  /// In en, this message translates to:
  /// **'Use a different new email'**
  String get changeEmailUseOther;

  /// Validation: the new email equals the current one.
  ///
  /// In en, this message translates to:
  /// **'This is already your email.'**
  String get errorEmailSame;

  /// Error: another account has the new email.
  ///
  /// In en, this message translates to:
  /// **'This email is already in use.'**
  String get errorEmailInUse;

  /// Screen for changing the password: title.
  ///
  /// In en, this message translates to:
  /// **'Change password'**
  String get changePasswordTitle;

  /// Screen for changing the password: subtitle.
  ///
  /// In en, this message translates to:
  /// **'Your other devices will be signed out.'**
  String get changePasswordMessage;

  /// Label of the current password.
  ///
  /// In en, this message translates to:
  /// **'Current password'**
  String get currentPasswordLabel;

  /// Error: wrong current password.
  ///
  /// In en, this message translates to:
  /// **'Your current password is incorrect.'**
  String get errorCurrentPassword;

  /// Screen for picking an avatar: title.
  ///
  /// In en, this message translates to:
  /// **'Your picture'**
  String get avatarTitle;

  /// Button that opens the avatar canvas.
  ///
  /// In en, this message translates to:
  /// **'Draw your own'**
  String get avatarDraw;

  /// Button that opens the avatar canvas with the current drawing.
  ///
  /// In en, this message translates to:
  /// **'Edit your drawing'**
  String get avatarRedraw;

  /// Avatar choice: no picture, only the coloured circle with the initial.
  ///
  /// In en, this message translates to:
  /// **'Just my initial'**
  String get avatarNone;

  /// Heading over the ready-made pictures.
  ///
  /// In en, this message translates to:
  /// **'Or pick one'**
  String get avatarPickOne;

  /// Avatar canvas: title.
  ///
  /// In en, this message translates to:
  /// **'Draw your picture'**
  String get avatarEditorTitle;

  /// Avatar canvas: note over the canvas.
  ///
  /// In en, this message translates to:
  /// **'Others see what\'s inside the circle.'**
  String get avatarEditorHint;

  /// Avatar canvas: label for screen readers.
  ///
  /// In en, this message translates to:
  /// **'Canvas for your picture'**
  String get avatarCanvasLabel;

  /// Avatar canvas: the drawing is over the limit.
  ///
  /// In en, this message translates to:
  /// **'There\'s too much detail for a small picture. Undo a few strokes to save it.'**
  String get avatarTooDetailed;

  /// Avatar canvas: question when leaving with changes.
  ///
  /// In en, this message translates to:
  /// **'Leave without saving?'**
  String get avatarLeaveTitle;

  /// Avatar canvas: text of that question.
  ///
  /// In en, this message translates to:
  /// **'Your changes to the drawing will be lost.'**
  String get avatarLeaveMessage;

  /// Avatar canvas: question before clearing it.
  ///
  /// In en, this message translates to:
  /// **'Everything in the circle will be erased.'**
  String get avatarClearMessage;

  /// Name of a ready-made avatar, for screen readers.
  ///
  /// In en, this message translates to:
  /// **'Smiling face'**
  String get avatarPresetFaceSmile;

  /// Name of a ready-made avatar, for screen readers.
  ///
  /// In en, this message translates to:
  /// **'Winking face'**
  String get avatarPresetFaceWink;

  /// Name of a ready-made avatar, for screen readers.
  ///
  /// In en, this message translates to:
  /// **'Laughing face'**
  String get avatarPresetFaceLaugh;

  /// Name of a ready-made avatar, for screen readers.
  ///
  /// In en, this message translates to:
  /// **'Face with sunglasses'**
  String get avatarPresetFaceCool;

  /// Name of a ready-made avatar, for screen readers.
  ///
  /// In en, this message translates to:
  /// **'Sleepy face'**
  String get avatarPresetFaceSleepy;

  /// Name of a ready-made avatar, for screen readers.
  ///
  /// In en, this message translates to:
  /// **'Surprised face'**
  String get avatarPresetFaceSurprised;

  /// Name of a ready-made avatar, for screen readers.
  ///
  /// In en, this message translates to:
  /// **'Shy face'**
  String get avatarPresetFaceShy;

  /// Name of a ready-made avatar, for screen readers.
  ///
  /// In en, this message translates to:
  /// **'Face with its tongue out'**
  String get avatarPresetFaceTongue;

  /// Name of a ready-made avatar, for screen readers.
  ///
  /// In en, this message translates to:
  /// **'Cat'**
  String get avatarPresetCat;

  /// Name of a ready-made avatar, for screen readers.
  ///
  /// In en, this message translates to:
  /// **'Bear'**
  String get avatarPresetBear;

  /// Name of a ready-made avatar, for screen readers.
  ///
  /// In en, this message translates to:
  /// **'Bunny'**
  String get avatarPresetBunny;

  /// Name of a ready-made avatar, for screen readers.
  ///
  /// In en, this message translates to:
  /// **'Fox'**
  String get avatarPresetFox;

  /// Name of a ready-made avatar, for screen readers.
  ///
  /// In en, this message translates to:
  /// **'Panda'**
  String get avatarPresetPanda;

  /// Name of a ready-made avatar, for screen readers.
  ///
  /// In en, this message translates to:
  /// **'Frog'**
  String get avatarPresetFrog;

  /// Name of a ready-made avatar, for screen readers.
  ///
  /// In en, this message translates to:
  /// **'Chick'**
  String get avatarPresetChick;

  /// Name of a ready-made avatar, for screen readers.
  ///
  /// In en, this message translates to:
  /// **'Penguin'**
  String get avatarPresetPenguin;

  /// Name of a ready-made avatar, for screen readers.
  ///
  /// In en, this message translates to:
  /// **'Owl'**
  String get avatarPresetOwl;

  /// Name of a ready-made avatar, for screen readers.
  ///
  /// In en, this message translates to:
  /// **'Fish'**
  String get avatarPresetFish;

  /// Name of a ready-made avatar, for screen readers.
  ///
  /// In en, this message translates to:
  /// **'Star'**
  String get avatarPresetStar;

  /// Name of a ready-made avatar, for screen readers.
  ///
  /// In en, this message translates to:
  /// **'Heart'**
  String get avatarPresetHeart;

  /// Name of a ready-made avatar, for screen readers.
  ///
  /// In en, this message translates to:
  /// **'Flower'**
  String get avatarPresetFlower;

  /// Name of a ready-made avatar, for screen readers.
  ///
  /// In en, this message translates to:
  /// **'Sun'**
  String get avatarPresetSun;

  /// Name of a ready-made avatar, for screen readers.
  ///
  /// In en, this message translates to:
  /// **'Moon'**
  String get avatarPresetMoon;

  /// Name of a ready-made avatar, for screen readers.
  ///
  /// In en, this message translates to:
  /// **'Cloud'**
  String get avatarPresetCloud;

  /// Menu of a board: ask all members to delete it.
  ///
  /// In en, this message translates to:
  /// **'Delete for everyone'**
  String get deleteBoard;

  /// Dialog before asking the members to delete the board: title.
  ///
  /// In en, this message translates to:
  /// **'Ask everyone to delete this board?'**
  String get deleteBoardAskTitle;

  /// Dialog before asking the members to delete the board: message.
  ///
  /// In en, this message translates to:
  /// **'It is deleted only if all members agree within {days} days. Its drawings, photos and community posts are then gone for good.'**
  String deleteBoardAskMessage(int days);

  /// Dialog before asking the members to delete the board: confirm button.
  ///
  /// In en, this message translates to:
  /// **'Ask them'**
  String get deleteBoardAskConfirm;

  /// Dialog before the only member deletes the board: title.
  ///
  /// In en, this message translates to:
  /// **'Delete this board?'**
  String get deleteBoardAloneTitle;

  /// Dialog before the only member deletes the board: message.
  ///
  /// In en, this message translates to:
  /// **'You\'re its only member, so it is deleted right away. Its drawings, photos and community posts are gone for good.'**
  String get deleteBoardAloneMessage;

  /// Confirm button that deletes a board.
  ///
  /// In en, this message translates to:
  /// **'Delete'**
  String get deleteBoardConfirm;

  /// Short message after asking the members to delete the board.
  ///
  /// In en, this message translates to:
  /// **'Request sent. The board is deleted once everyone agrees.'**
  String get deletionAsked;

  /// Room: title of the banner while members vote on deleting the board.
  ///
  /// In en, this message translates to:
  /// **'{name} wants to delete this board for everyone'**
  String deletionBannerTitle(String name);

  /// Same banner, for whoever asked.
  ///
  /// In en, this message translates to:
  /// **'You asked to delete this board for everyone'**
  String get deletionBannerTitleMine;

  /// Same banner, when whoever asked is no member any more.
  ///
  /// In en, this message translates to:
  /// **'Delete this board for everyone?'**
  String get deletionBannerTitleUnknown;

  /// Same banner: the votes so far and the time that is left.
  ///
  /// In en, this message translates to:
  /// **'{votes} of {members} agreed · {days, plural, =1{last day} other{{days} days left}}'**
  String deletionProgress(int votes, int members, int days);

  /// Same banner, screen reader label of a member who voted yes.
  ///
  /// In en, this message translates to:
  /// **'{name} agreed'**
  String deletionAgreedLabel(String name);

  /// Same banner, screen reader label of a member who did not vote.
  ///
  /// In en, this message translates to:
  /// **'{name} hasn\'t answered yet'**
  String deletionWaitingLabel(String name);

  /// Same banner: button to agree.
  ///
  /// In en, this message translates to:
  /// **'Yes, delete'**
  String get deletionYes;

  /// Same banner: button to refuse, which cancels the request.
  ///
  /// In en, this message translates to:
  /// **'No, keep it'**
  String get deletionNo;

  /// Same banner, for someone who agreed or asked: button that ends the request.
  ///
  /// In en, this message translates to:
  /// **'Cancel the request'**
  String get deletionCancel;

  /// Same banner: tooltip of the button that folds it.
  ///
  /// In en, this message translates to:
  /// **'Show less'**
  String get deletionBannerCollapse;

  /// Same banner: tooltip of the button that unfolds it.
  ///
  /// In en, this message translates to:
  /// **'Show the votes'**
  String get deletionBannerExpand;

  /// Dialog before voting yes: title.
  ///
  /// In en, this message translates to:
  /// **'Delete this board for everyone?'**
  String get deletionYesConfirmTitle;

  /// Dialog before voting yes: message.
  ///
  /// In en, this message translates to:
  /// **'Once all members agree, its drawings, photos and community posts are gone for good.'**
  String get deletionYesConfirmMessage;

  /// Dialog before voting yes: message for the last member to answer.
  ///
  /// In en, this message translates to:
  /// **'Everyone else agreed, so it is deleted right away. Its drawings, photos and community posts are gone for good.'**
  String get deletionYesConfirmLast;

  /// Short message after voting yes.
  ///
  /// In en, this message translates to:
  /// **'Your answer is in. The board is deleted once everyone agrees.'**
  String get deletionVoteRecorded;

  /// Short message after voting no.
  ///
  /// In en, this message translates to:
  /// **'The request was cancelled. The board stays.'**
  String get deletionCancelled;

  /// Badge on a board in a list: the user has not voted on deleting it yet. Keep it short.
  ///
  /// In en, this message translates to:
  /// **'Vote on deleting'**
  String get deletionBadgeVote;

  /// Badge on a board in a list: the user agreed to delete it and waits for the others. Keep it short.
  ///
  /// In en, this message translates to:
  /// **'Deletion pending'**
  String get deletionBadgePending;

  /// Room: title when opening a board that its members deleted.
  ///
  /// In en, this message translates to:
  /// **'This board was deleted'**
  String get roomDeletedTitle;

  /// Room: message when opening a board that its members deleted.
  ///
  /// In en, this message translates to:
  /// **'All of its members agreed to delete it.'**
  String get roomDeletedMessage;

  /// Message after a board was deleted, also for someone who was in its room.
  ///
  /// In en, this message translates to:
  /// **'The board “{title}” was deleted for everyone.'**
  String boardDeletedNamed(String title);

  /// Leave confirmation when leaving completes the vote on deleting the board.
  ///
  /// In en, this message translates to:
  /// **'Everyone else agreed to delete this board. If you leave now, it is deleted for everyone.'**
  String get leaveBoardDeletesMessage;

  /// Remove confirmation when it completes the vote on deleting the board.
  ///
  /// In en, this message translates to:
  /// **'Everyone else agreed to delete this board. If you remove {name} now, it is deleted for everyone.'**
  String removeMemberDeletesMessage(String name);

  /// Menu of a finished board: take it off the user's own list.
  ///
  /// In en, this message translates to:
  /// **'Remove from my list'**
  String get hideBoard;

  /// Short message after that, with an undo button.
  ///
  /// In en, this message translates to:
  /// **'Removed from your list only.'**
  String get boardHidden;

  /// Tooltip of the menu of a finished board.
  ///
  /// In en, this message translates to:
  /// **'Options for {title}'**
  String finishedBoardOptions(String title);

  /// Board error: only a board that is over can be taken off the list.
  ///
  /// In en, this message translates to:
  /// **'This board is still active. You can leave it instead.'**
  String get boardErrorStillLive;

  /// Board error: there is an open request to delete it.
  ///
  /// In en, this message translates to:
  /// **'Someone already asked to delete this board.'**
  String get boardErrorDeletionPending;

  /// Board error: asking to delete a board again too soon.
  ///
  /// In en, this message translates to:
  /// **'You asked a short while ago. You can ask again in {hours, plural, =1{1 hour} other{{hours} hours}}.'**
  String boardErrorDeletionCooldown(int hours);

  /// Board error: voting on a request that is not open any more.
  ///
  /// In en, this message translates to:
  /// **'The request was cancelled or has expired.'**
  String get boardErrorDeletionNotPending;

  /// Board error: a stroke has a locked brush.
  ///
  /// In en, this message translates to:
  /// **'A line was drawn with a brush you haven\'t unlocked yet. Undo it to save the rest.'**
  String get boardErrorBrushLocked;

  /// Error: wearing or showing something that is locked.
  ///
  /// In en, this message translates to:
  /// **'You haven\'t unlocked this yet.'**
  String get rewardErrorLocked;

  /// Error: too many achievements on the profile.
  ///
  /// In en, this message translates to:
  /// **'Your profile can show {max} achievements. Take one off first.'**
  String showcaseFull(int max);

  /// Title of the brush picker, and of the brushes on the rewards screen.
  ///
  /// In en, this message translates to:
  /// **'Brushes'**
  String get brushesTitle;

  /// The pen without a brush.
  ///
  /// In en, this message translates to:
  /// **'Plain line'**
  String get brushPlain;

  /// Name of the brush brush_dip, the same as in public.rewards.
  ///
  /// In en, this message translates to:
  /// **'Dip pen'**
  String get brushDip;

  /// Name of the brush brush_pencil, the same as in public.rewards.
  ///
  /// In en, this message translates to:
  /// **'Pencil'**
  String get brushPencil;

  /// Name of the brush brush_dip_soft, the same as in public.rewards.
  ///
  /// In en, this message translates to:
  /// **'Soft dip pen'**
  String get brushDipSoft;

  /// Name of the brush brush_spray, the same as in public.rewards.
  ///
  /// In en, this message translates to:
  /// **'Airbrush'**
  String get brushSpray;

  /// Name of the brush brush_stars, the same as in public.rewards.
  ///
  /// In en, this message translates to:
  /// **'Stars'**
  String get brushStars;

  /// Label of the pen button while a brush is chosen.
  ///
  /// In en, this message translates to:
  /// **'Pen, {brush}'**
  String toolPenWithBrush(String brush);

  /// Screen reader label of a locked brush, frame or title.
  ///
  /// In en, this message translates to:
  /// **'{name}, locked. {how}'**
  String rewardLockedLabel(String name, String how);

  /// How to unlock a reward.
  ///
  /// In en, this message translates to:
  /// **'Reach level {level}'**
  String unlockAtLevel(int level);

  /// How to unlock a reward.
  ///
  /// In en, this message translates to:
  /// **'Achievement: {title}'**
  String unlockByAchievement(String title);

  /// A user's level.
  ///
  /// In en, this message translates to:
  /// **'Level {level}'**
  String progressLevel(int level);

  /// Experience points so far, and those the next level starts at.
  ///
  /// In en, this message translates to:
  /// **'{xp} / {next} XP'**
  String progressXp(int xp, int next);

  /// How far the next level is.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{1 XP} other{{count} XP}} to level {level}'**
  String progressXpMissing(int count, int level);

  /// Explains experience points on the achievements screen.
  ///
  /// In en, this message translates to:
  /// **'You get points for finishing boards together, playing challenge rounds, publishing, and the reactions you receive. Each has a daily limit. Time spent in the app never counts.'**
  String get progressHow;

  /// Title when the level and achievements could not be loaded.
  ///
  /// In en, this message translates to:
  /// **'Couldn\'t load your progress'**
  String get progressError;

  /// Title of the achievements screen, and the button to it.
  ///
  /// In en, this message translates to:
  /// **'Achievements'**
  String get achievementsTitle;

  /// How many achievements are unlocked.
  ///
  /// In en, this message translates to:
  /// **'{unlocked} of {total} unlocked'**
  String achievementsCount(int unlocked, int total);

  /// Progress towards an achievement.
  ///
  /// In en, this message translates to:
  /// **'{progress} / {threshold}'**
  String achievementProgress(int progress, int threshold);

  /// State of an achievement.
  ///
  /// In en, this message translates to:
  /// **'Unlocked'**
  String get achievementUnlocked;

  /// What an achievement unlocks.
  ///
  /// In en, this message translates to:
  /// **'Reward: {name}'**
  String achievementReward(String name);

  /// Explains the pins on the achievements screen.
  ///
  /// In en, this message translates to:
  /// **'Tap the pin to show up to {max} achievements on your profile.'**
  String showcaseHint(int max);

  /// Pin button of an achievement.
  ///
  /// In en, this message translates to:
  /// **'Show {title} on your profile'**
  String showcaseAdd(String title);

  /// Pin button of an achievement that is shown.
  ///
  /// In en, this message translates to:
  /// **'Take {title} off your profile'**
  String showcaseRemove(String title);

  /// Title of the rewards screen, and the button to it.
  ///
  /// In en, this message translates to:
  /// **'Rewards'**
  String get rewardsTitle;

  /// Under the title of the rewards screen.
  ///
  /// In en, this message translates to:
  /// **'They change how things look and nothing else.'**
  String get rewardsHint;

  /// Section of the rewards screen.
  ///
  /// In en, this message translates to:
  /// **'Picture frames'**
  String get rewardFrames;

  /// Section of the rewards screen.
  ///
  /// In en, this message translates to:
  /// **'Titles'**
  String get rewardTitles;

  /// Choice on the rewards screen.
  ///
  /// In en, this message translates to:
  /// **'No frame'**
  String get rewardNoFrame;

  /// Choice on the rewards screen.
  ///
  /// In en, this message translates to:
  /// **'No title'**
  String get rewardNoTitle;

  /// Explains where brushes are chosen.
  ///
  /// In en, this message translates to:
  /// **'To choose a brush while drawing, tap the pen again.'**
  String get rewardBrushesHint;

  /// Message after reaching a level.
  ///
  /// In en, this message translates to:
  /// **'You reached level {level}!'**
  String toastLevelUp(int level);

  /// Message after unlocking an achievement.
  ///
  /// In en, this message translates to:
  /// **'Achievement unlocked: {title}'**
  String toastAchievement(String title);

  /// Message after unlocking several achievements at once.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{1 achievement unlocked} other{{count} achievements unlocked}}'**
  String toastAchievements(int count);

  /// Shown in the profile of a board member.
  ///
  /// In en, this message translates to:
  /// **'Couldn\'t load this profile'**
  String get memberProfileError;

  /// Which of several artists has a title.
  ///
  /// In en, this message translates to:
  /// **'{name}: {title}'**
  String titleAfterName(String name, String title);

  /// A title users can wear next to their name. Same text as in the database.
  ///
  /// In en, this message translates to:
  /// **'First Spark'**
  String get titleCompany;

  /// A title users can wear next to their name. Same text as in the database.
  ///
  /// In en, this message translates to:
  /// **'Quill of the margins'**
  String get titleMargins;

  /// A title users can wear next to their name. Same text as in the database.
  ///
  /// In en, this message translates to:
  /// **'Spotlight Stealer'**
  String get titleStar;

  /// A title users can wear next to their name. Same text as in the database.
  ///
  /// In en, this message translates to:
  /// **'Colour Storm'**
  String get titleColours;

  /// A title users can wear next to their name. Same text as in the database.
  ///
  /// In en, this message translates to:
  /// **'Talk of the Gallery'**
  String get titleGallery;

  /// A title users can wear next to their name. Same text as in the database.
  ///
  /// In en, this message translates to:
  /// **'Box of memories'**
  String get titleMemories;

  /// A title users can wear next to their name. Same text as in the database.
  ///
  /// In en, this message translates to:
  /// **'Studio Legend'**
  String get titleTeam;

  /// A title users can wear next to their name. Same text as in the database.
  ///
  /// In en, this message translates to:
  /// **'Reign of Ink'**
  String get titleInk;

  /// Title of the card on Home with the same drawing idea for everyone.
  ///
  /// In en, this message translates to:
  /// **'Idea of the day'**
  String get dailyIdeaTitle;

  /// Opens a private board with the idea of the day.
  ///
  /// In en, this message translates to:
  /// **'Draw it alone'**
  String get dailyIdeaAlone;

  /// Opens the form for a new board with the idea of the day.
  ///
  /// In en, this message translates to:
  /// **'Draw it with others'**
  String get dailyIdeaTogether;

  /// Button that takes the idea of the day off Home.
  ///
  /// In en, this message translates to:
  /// **'Hide this idea'**
  String get dailyIdeaDismiss;

  /// The idea a board was opened with, shown above the canvas.
  ///
  /// In en, this message translates to:
  /// **'Idea: {text}'**
  String boardIdeaLabel(String text);

  /// Under the title of the form for a board with the idea of the day.
  ///
  /// In en, this message translates to:
  /// **'A free canvas with the idea of the day.'**
  String get createIdeaSubtitle;

  /// The idea of the day is too old to open a board with.
  ///
  /// In en, this message translates to:
  /// **'This idea is from an earlier day. Go back home for a newer one.'**
  String get ideaErrorNotAvailable;

  /// Tab of the community with the event of the week. Keep it short.
  ///
  /// In en, this message translates to:
  /// **'Weekly event'**
  String get eventTab;

  /// Above the theme of the weekly event.
  ///
  /// In en, this message translates to:
  /// **'This week\'s theme'**
  String get eventThemeLabel;

  /// Until the weekly event ends.
  ///
  /// In en, this message translates to:
  /// **'{days, plural, =1{1 day left} other{{days} days left}}'**
  String eventDaysLeft(int days);

  /// Until the weekly event ends, on its last day.
  ///
  /// In en, this message translates to:
  /// **'{hours, plural, =1{1 hour left} other{{hours} hours left}}'**
  String eventHoursLeft(int hours);

  /// Until the weekly event ends.
  ///
  /// In en, this message translates to:
  /// **'Less than an hour left'**
  String get eventLastHour;

  /// How to take part in the weekly event.
  ///
  /// In en, this message translates to:
  /// **'Draw it on any board, then add it to the event when you publish.'**
  String get eventHowTo;

  /// The weekly event has no posts.
  ///
  /// In en, this message translates to:
  /// **'No drawings yet'**
  String get eventEmpty;

  /// The weekly event has no posts.
  ///
  /// In en, this message translates to:
  /// **'Drawings people add to the event show up here.'**
  String get eventEmptyMessage;

  /// There is no weekly event.
  ///
  /// In en, this message translates to:
  /// **'No event right now'**
  String get eventNone;

  /// There is no weekly event.
  ///
  /// In en, this message translates to:
  /// **'Come back later for a new theme.'**
  String get eventNoneMessage;

  /// Loading the weekly event failed.
  ///
  /// In en, this message translates to:
  /// **'Couldn\'t load the event'**
  String get eventError;

  /// Button and title of the list of earlier weekly events.
  ///
  /// In en, this message translates to:
  /// **'Past events'**
  String get eventPast;

  /// The list of earlier weekly events is empty.
  ///
  /// In en, this message translates to:
  /// **'No past events yet'**
  String get eventPastEmpty;

  /// The list of earlier weekly events is empty.
  ///
  /// In en, this message translates to:
  /// **'An event shows up here when its week is over.'**
  String get eventPastEmptyMessage;

  /// Loading the earlier weekly events failed.
  ///
  /// In en, this message translates to:
  /// **'Couldn\'t load the past events'**
  String get eventPastError;

  /// Loads more past events.
  ///
  /// In en, this message translates to:
  /// **'Show older ones'**
  String get eventPastMore;

  /// When a past weekly event was.
  ///
  /// In en, this message translates to:
  /// **'{weeks, plural, =1{Last week} other{{weeks} weeks ago}}'**
  String eventWeeksAgo(int weeks);

  /// Switch when publishing a drawing. The theme is shown under it.
  ///
  /// In en, this message translates to:
  /// **'Add it to this week\'s event'**
  String get eventPublishSwitch;

  /// The week of the event ended.
  ///
  /// In en, this message translates to:
  /// **'This event is over. You can still publish without it.'**
  String get eventErrorOver;

  /// Title of the screen with friends, requests and invites.
  ///
  /// In en, this message translates to:
  /// **'Friends'**
  String get friendsTitle;

  /// Read by screen readers for the friends button with a badge: requests and invites.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{Friends, 1 waiting for an answer} other{Friends, {count} waiting for an answer}}'**
  String friendsWaitingLabel(int count);

  /// Loading the friends failed.
  ///
  /// In en, this message translates to:
  /// **'Couldn\'t load your friends'**
  String get friendsError;

  /// The list of friends is empty.
  ///
  /// In en, this message translates to:
  /// **'No friends yet'**
  String get friendsEmpty;

  /// The list of friends is empty.
  ///
  /// In en, this message translates to:
  /// **'Search for someone by name or username, or open their profile on a board you share.'**
  String get friendsEmptyMessage;

  /// Label of the field that searches for people.
  ///
  /// In en, this message translates to:
  /// **'Find someone'**
  String get friendSearchLabel;

  /// Hint in the field that searches for people.
  ///
  /// In en, this message translates to:
  /// **'Username or name'**
  String get friendSearchHint;

  /// Tooltip of the button that empties the search field.
  ///
  /// In en, this message translates to:
  /// **'Clear search'**
  String get friendSearchClear;

  /// Button of a search result: sends a friend request.
  ///
  /// In en, this message translates to:
  /// **'Add'**
  String get friendSearchAdd;

  /// Shown on a search result who is a friend already.
  ///
  /// In en, this message translates to:
  /// **'Friend'**
  String get friendSearchFriend;

  /// Title when a search finds nobody.
  ///
  /// In en, this message translates to:
  /// **'Nobody found'**
  String get friendSearchEmpty;

  /// Message when a search finds nobody.
  ///
  /// In en, this message translates to:
  /// **'Check the spelling. Some people only come up for their full username.'**
  String get friendSearchEmptyMessage;

  /// Title when a search failed.
  ///
  /// In en, this message translates to:
  /// **'Couldn\'t search'**
  String get friendSearchError;

  /// Asks before a friend request is taken back.
  ///
  /// In en, this message translates to:
  /// **'Withdraw your request to {name}?'**
  String friendWithdrawTitle(String name);

  /// Asks before a friend request is taken back.
  ///
  /// In en, this message translates to:
  /// **'You can send a new one later.'**
  String get friendWithdrawMessage;

  /// Confirms taking a friend request back.
  ///
  /// In en, this message translates to:
  /// **'Withdraw'**
  String get friendWithdrawConfirm;

  /// Asked once, when the friends screen is opened. Neutral: neither answer is better.
  ///
  /// In en, this message translates to:
  /// **'May others find you by searching your name?'**
  String get discoverableQuestion;

  /// Below the question whether others may find this user.
  ///
  /// In en, this message translates to:
  /// **'You can change this later in your account.'**
  String get discoverableQuestionNote;

  /// Answer to a question.
  ///
  /// In en, this message translates to:
  /// **'Yes'**
  String get answerYes;

  /// Answer to a question.
  ///
  /// In en, this message translates to:
  /// **'No'**
  String get answerNo;

  /// Setting on the account screen.
  ///
  /// In en, this message translates to:
  /// **'Show me in search'**
  String get discoverableTitle;

  /// Explains the setting that shows the user in search.
  ///
  /// In en, this message translates to:
  /// **'Others can find you by your name or part of it. When this is off, people you have nothing to do with only find you by your full username, and see nothing else.'**
  String get discoverableNote;

  /// Asks somebody to be friends.
  ///
  /// In en, this message translates to:
  /// **'Add friend'**
  String get friendAdd;

  /// Button of a search result: this user asked them. Tapping it asks whether to take the request back.
  ///
  /// In en, this message translates to:
  /// **'Request sent'**
  String get friendRequestSent;

  /// They had asked too, or their request was accepted.
  ///
  /// In en, this message translates to:
  /// **'You\'re friends now.'**
  String get friendsNow;

  /// Section of the friends screen.
  ///
  /// In en, this message translates to:
  /// **'Board invites'**
  String get friendSectionInvites;

  /// Section of the friends screen: people who asked this user.
  ///
  /// In en, this message translates to:
  /// **'Requests'**
  String get friendSectionReceived;

  /// Section of the friends screen: people this user asked.
  ///
  /// In en, this message translates to:
  /// **'Waiting for an answer'**
  String get friendSectionSent;

  /// Section of the friends screen.
  ///
  /// In en, this message translates to:
  /// **'Blocked'**
  String get friendSectionBlocked;

  /// Accepts a friend request.
  ///
  /// In en, this message translates to:
  /// **'Accept'**
  String get friendAccept;

  /// Declines a friend request or an invite. The other one is not told.
  ///
  /// In en, this message translates to:
  /// **'Decline'**
  String get friendDecline;

  /// Takes back a friend request.
  ///
  /// In en, this message translates to:
  /// **'Cancel request'**
  String get friendCancelRequest;

  /// Ends a friendship.
  ///
  /// In en, this message translates to:
  /// **'Remove friend'**
  String get friendRemove;

  /// Confirmation title.
  ///
  /// In en, this message translates to:
  /// **'Remove {name} from your friends?'**
  String friendRemoveTitle(String name);

  /// Confirmation of ending a friendship.
  ///
  /// In en, this message translates to:
  /// **'They aren\'t told. You can send a new request later.'**
  String get friendRemoveMessage;

  /// Confirms ending a friendship.
  ///
  /// In en, this message translates to:
  /// **'Remove'**
  String get friendRemoveConfirm;

  /// Blocks somebody.
  ///
  /// In en, this message translates to:
  /// **'Block'**
  String get friendBlock;

  /// Confirmation title.
  ///
  /// In en, this message translates to:
  /// **'Block {name}?'**
  String friendBlockTitle(String name);

  /// What blocking somebody does.
  ///
  /// In en, this message translates to:
  /// **'You stop being friends, and neither of you can send the other requests or invites. Random join won\'t bring you together. They aren\'t told. Boards you already share stay as they are.'**
  String get friendBlockMessage;

  /// Ends blocking somebody.
  ///
  /// In en, this message translates to:
  /// **'Unblock'**
  String get friendUnblock;

  /// After blocking somebody.
  ///
  /// In en, this message translates to:
  /// **'{name} is blocked.'**
  String friendBlocked(String name);

  /// On the profile of a friend.
  ///
  /// In en, this message translates to:
  /// **'You\'re friends'**
  String get friendIsFriend;

  /// Tooltip of the menu of a friend.
  ///
  /// In en, this message translates to:
  /// **'Actions for {name}'**
  String friendMenuLabel(String name);

  /// Menu item of a private room and title of its sheet.
  ///
  /// In en, this message translates to:
  /// **'Invite friends'**
  String get inviteFriends;

  /// Invites a friend to a board.
  ///
  /// In en, this message translates to:
  /// **'Invite'**
  String get inviteSend;

  /// A friend was already invited to this board.
  ///
  /// In en, this message translates to:
  /// **'Invited'**
  String get inviteSent;

  /// A friend who is a member of this board.
  ///
  /// In en, this message translates to:
  /// **'On this board'**
  String get inviteInRoom;

  /// The sheet for inviting friends is empty.
  ///
  /// In en, this message translates to:
  /// **'Friends you add show up here, so you can invite them in one tap.'**
  String get inviteNoFriends;

  /// Under the title of the sheet for inviting friends.
  ///
  /// In en, this message translates to:
  /// **'{days, plural, =1{An invite ends after 1 day, or with the board.} other{An invite ends after {days} days, or with the board.}}'**
  String inviteSheetNote(int days);

  /// Who sent an invite to a board.
  ///
  /// In en, this message translates to:
  /// **'From {name}'**
  String inviteFrom(String name);

  /// Accepts an invite to a board.
  ///
  /// In en, this message translates to:
  /// **'Join'**
  String get inviteJoin;

  /// Nobody has this username, or they cannot be asked. Must not say which.
  ///
  /// In en, this message translates to:
  /// **'This user isn\'t available. Check the username.'**
  String get friendErrorUnavailable;

  /// Limit on looking up usernames.
  ///
  /// In en, this message translates to:
  /// **'Too many names that were not found. Try again in {minutes, plural, =1{1 minute} other{{minutes} minutes}}.'**
  String friendErrorLookups(int minutes);

  /// Shown when the user searched for people too often.
  ///
  /// In en, this message translates to:
  /// **'Too many searches. Try again in {minutes, plural, =1{1 minute} other{{minutes} minutes}}.'**
  String friendErrorSearches(int minutes);

  /// Shown when the user searched for people too often in a day.
  ///
  /// In en, this message translates to:
  /// **'Too many searches today. Try again in {hours, plural, =1{1 hour} other{{hours} hours}}.'**
  String friendErrorSearchesDay(int hours);

  /// Limit on friend requests.
  ///
  /// In en, this message translates to:
  /// **'You can send {max} requests a day. Try again in {hours, plural, =1{1 hour} other{{hours} hours}}.'**
  String friendErrorRequestLimit(int max, int hours);

  /// The user tried to add themselves.
  ///
  /// In en, this message translates to:
  /// **'This is your own username.'**
  String get friendErrorSelf;

  /// Asking somebody who is a friend.
  ///
  /// In en, this message translates to:
  /// **'You\'re already friends.'**
  String get friendErrorAlready;

  /// Asking somebody this user blocked.
  ///
  /// In en, this message translates to:
  /// **'You blocked this user. Unblock them first.'**
  String get friendErrorBlocked;

  /// Limit on friends.
  ///
  /// In en, this message translates to:
  /// **'You have {max} friends, which is the most possible.'**
  String friendErrorLimit(int max);

  /// The other user has as many friends as possible.
  ///
  /// In en, this message translates to:
  /// **'They can\'t add more friends.'**
  String get friendErrorLimitOther;

  /// The friend request was cancelled or answered already.
  ///
  /// In en, this message translates to:
  /// **'This request is no longer there.'**
  String get friendErrorRequestGone;

  /// Inviting somebody who is no friend.
  ///
  /// In en, this message translates to:
  /// **'You can only invite friends.'**
  String get friendErrorNotFriends;

  /// Inviting a member of the board.
  ///
  /// In en, this message translates to:
  /// **'Already on this board.'**
  String get inviteErrorMember;

  /// Inviting somebody who was removed from the board.
  ///
  /// In en, this message translates to:
  /// **'An admin removed them from this board. Only an admin can invite them.'**
  String get inviteErrorRemoved;

  /// Accepting an invite that is no longer valid.
  ///
  /// In en, this message translates to:
  /// **'This invite has ended.'**
  String get inviteErrorGone;

  /// A title users can wear next to their name. Same text as in the database.
  ///
  /// In en, this message translates to:
  /// **'Never Misses a Week'**
  String get titleWeeks;

  /// An avatar frame. Same text as in the database.
  ///
  /// In en, this message translates to:
  /// **'Shooting stars'**
  String get framePencil;

  /// An avatar frame. Same text as in the database.
  ///
  /// In en, this message translates to:
  /// **'Little garden'**
  String get frameDots;

  /// An avatar frame. Same text as in the database.
  ///
  /// In en, this message translates to:
  /// **'Almond blossom'**
  String get framePetals;

  /// An avatar frame. Same text as in the database.
  ///
  /// In en, this message translates to:
  /// **'Shadow eyes'**
  String get frameSun;

  /// An avatar frame. Same text as in the database.
  ///
  /// In en, this message translates to:
  /// **'Skull ring'**
  String get frameZigzag;

  /// An avatar frame. Same text as in the database.
  ///
  /// In en, this message translates to:
  /// **'Lace and bow'**
  String get frameScallop;

  /// An avatar frame. Same text as in the database.
  ///
  /// In en, this message translates to:
  /// **'Blue picnic'**
  String get frameConfetti;

  /// An avatar frame. Same text as in the database.
  ///
  /// In en, this message translates to:
  /// **'Star halo'**
  String get frameAurora;

  /// An avatar frame. Same text as in the database.
  ///
  /// In en, this message translates to:
  /// **'Cat and wave'**
  String get frameBunting;

  /// An avatar frame. Same text as in the database.
  ///
  /// In en, this message translates to:
  /// **'Black wreath'**
  String get frameNight;

  /// An avatar frame. Same text as in the database.
  ///
  /// In en, this message translates to:
  /// **'Night roses'**
  String get frameRoses;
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
