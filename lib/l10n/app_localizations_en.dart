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

  @override
  String get homeGreetingNoName => 'Hi!';

  @override
  String get welcomeTagline => 'Draw together with friends in shared rooms.';

  @override
  String get welcomeCreateAccount => 'Create account';

  @override
  String get welcomeSignIn => 'Sign in';

  @override
  String get signUpTitle => 'Create your account';

  @override
  String get signUpSubtitle => 'It only takes a minute.';

  @override
  String get signUpSubmit => 'Create account';

  @override
  String get haveAccountPrompt => 'Already have an account?';

  @override
  String get displayNameLabel => 'Display name';

  @override
  String get displayNameHelper => 'How your friends will see you';

  @override
  String get usernameLabel => 'Username';

  @override
  String get usernameHelper =>
      '3–20 characters: lowercase English letters, numbers and _';

  @override
  String get usernameChecking => 'Checking availability…';

  @override
  String get usernameAvailable => 'This username is available';

  @override
  String get usernameTaken => 'This username is taken. Try another one.';

  @override
  String get usernameCheckFailed => 'Couldn\'t check availability right now.';

  @override
  String get emailLabel => 'Email';

  @override
  String get passwordLabel => 'Password';

  @override
  String passwordHelper(int min) {
    return 'At least $min characters';
  }

  @override
  String get showPassword => 'Show password';

  @override
  String get hidePassword => 'Hide password';

  @override
  String get birthDateLabel => 'Date of birth';

  @override
  String get birthDateHint => 'Select your date of birth';

  @override
  String get birthDateHelper =>
      'Only used to confirm your age. Never shown to others.';

  @override
  String get errorDisplayNameEmpty => 'Enter a display name.';

  @override
  String errorDisplayNameTooLong(int max) {
    return 'Display name can be at most $max characters.';
  }

  @override
  String get errorUsernameEmpty => 'Choose a username.';

  @override
  String errorUsernameTooShort(int min) {
    return 'Username must be at least $min characters.';
  }

  @override
  String errorUsernameTooLong(int max) {
    return 'Username can be at most $max characters.';
  }

  @override
  String get errorUsernameInvalid =>
      'Use only lowercase English letters, numbers and _.';

  @override
  String get errorEmailEmpty => 'Enter your email.';

  @override
  String get errorEmailInvalid => 'Enter a valid email address.';

  @override
  String get errorPasswordEmpty => 'Enter a password.';

  @override
  String errorPasswordTooShort(int min) {
    return 'Password must be at least $min characters.';
  }

  @override
  String get errorPasswordsDontMatch => 'Passwords don\'t match.';

  @override
  String get errorBirthDateMissing => 'Select your date of birth.';

  @override
  String get errorBirthDateInFuture => 'Date of birth can\'t be in the future.';

  @override
  String errorTooYoung(int age) {
    return 'Sorry, you need to be at least $age to join. We\'d love to see you when you\'re older!';
  }

  @override
  String get errorOtpInvalid => 'Enter the 6-digit code.';

  @override
  String get verifyEmailTitle => 'Check your email';

  @override
  String get verifyEmailMessage => 'Enter the 6-digit code we sent to:';

  @override
  String get codeFieldLabel => 'Verification code';

  @override
  String get verifyButton => 'Verify';

  @override
  String get resendCode => 'Resend code';

  @override
  String resendCodeIn(int seconds) {
    String _temp0 = intl.Intl.pluralLogic(
      seconds,
      locale: localeName,
      other: 'Resend code in $seconds seconds',
      one: 'Resend code in 1 second',
    );
    return '$_temp0';
  }

  @override
  String get codeResent => 'We sent you a new code.';

  @override
  String get signInTitle => 'Welcome back';

  @override
  String get signInSubtitle => 'Sign in to keep drawing.';

  @override
  String get signInSubmit => 'Sign in';

  @override
  String get forgotPasswordLink => 'Forgot password?';

  @override
  String get noAccountPrompt => 'Don\'t have an account?';

  @override
  String get emailNotConfirmedCodeSent =>
      'Your email isn\'t confirmed yet. Enter the code we sent you.';

  @override
  String get forgotPasswordTitle => 'Reset your password';

  @override
  String get forgotPasswordEmailMessage =>
      'Enter your account email and we\'ll send you a 6-digit code.';

  @override
  String get sendCodeButton => 'Send code';

  @override
  String get forgotPasswordCodeMessage =>
      'If an account exists for this email, we sent a 6-digit code to:';

  @override
  String get useDifferentEmail => 'Use a different email';

  @override
  String get newPasswordTitle => 'Choose a new password';

  @override
  String get newPasswordLabel => 'New password';

  @override
  String get confirmPasswordLabel => 'Confirm password';

  @override
  String get savePasswordButton => 'Save password';

  @override
  String get passwordUpdated => 'Your password has been updated.';

  @override
  String get signOut => 'Sign out';

  @override
  String get authErrorInvalidCredentials => 'Incorrect email or password.';

  @override
  String get authErrorEmailNotConfirmed => 'Please confirm your email first.';

  @override
  String get authErrorEmailAlreadyRegistered =>
      'An account with this email already exists. Try signing in.';

  @override
  String get authErrorWeakPassword =>
      'This password is too weak. Try a longer one that mixes letters and numbers.';

  @override
  String get authErrorSamePassword =>
      'Your new password must be different from your old one.';

  @override
  String get authErrorInvalidCode => 'This code is incorrect or has expired.';

  @override
  String get authErrorInvalidEmail => 'This email address isn\'t valid.';

  @override
  String get authErrorTooManyRequests =>
      'Too many attempts. Please wait a moment and try again.';

  @override
  String get authErrorSignUpRejected =>
      'We couldn\'t create your account. Please check your details and try again.';

  @override
  String get authErrorSignUpDisabled => 'New sign-ups are closed right now.';

  @override
  String get authErrorNetwork =>
      'No connection. Check your internet and try again.';

  @override
  String get authErrorUnknown => 'Something went wrong. Please try again.';

  @override
  String get configErrorTitle => 'Can\'t start the app';

  @override
  String get configErrorMessage =>
      'The app can\'t connect to its server right now. Please update the app or try again later.';

  @override
  String get homeGreetingGuest => 'Welcome';

  @override
  String get guestAvatarLabel => 'Guest';

  @override
  String get welcomeContinueAsGuest => 'Continue as guest';

  @override
  String get accountGateTitle => 'Sign up to continue';

  @override
  String get accountGateMessage =>
      'Create a free account to make boards, join rooms and keep your drawings.';

  @override
  String get accountGateNotNow => 'Not now';

  @override
  String get guestBoardsTitle => 'Your boards will live here';

  @override
  String get guestBoardsMessage =>
      'Sign up to create boards and come back to them anytime.';

  @override
  String get guestProfileTitle => 'You\'re browsing as a guest';

  @override
  String get guestProfileMessage =>
      'Create an account to draw with friends and save your work.';

  @override
  String get continueWithGoogle => 'Continue with Google';

  @override
  String get orDivider => 'or';

  @override
  String get onboardingTitle => 'Complete your account';

  @override
  String get onboardingSubtitle =>
      'Just a few details and you\'re ready to draw.';

  @override
  String get onboardingSubmit => 'Continue';

  @override
  String get underAgeTitle => 'Sorry, you can\'t join yet';

  @override
  String underAgeMessage(int age) {
    return 'You need to be at least $age years old to use the app. We haven\'t kept any of your details. We\'d love to see you when you\'re older!';
  }

  @override
  String get underAgeDeleting => 'Removing your details…';

  @override
  String get underAgeDone => 'OK';

  @override
  String get underAgeDeleteFailed =>
      'We couldn\'t finish removing your details. Check your connection and try again.';

  @override
  String get retry => 'Try again';

  @override
  String get authErrorGoogleSignInFailed =>
      'Couldn\'t sign in with Google. Please try again.';

  @override
  String get authErrorInvalidDisplayName =>
      'This display name can\'t be used. Try another one.';

  @override
  String get authErrorInvalidBirthDate =>
      'Check your date of birth and try again.';

  @override
  String get authErrorProfileAlreadyExists => 'Your account is already set up.';

  @override
  String get authErrorNotSignedIn =>
      'Your session has ended. Please sign in again.';
}
