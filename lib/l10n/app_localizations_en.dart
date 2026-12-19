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
  String get usernameHelper => '3–20 characters: a–z, 0–9 and _';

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
  String get deleteAccount => 'Delete account';

  @override
  String get deleteAccountIntro => 'This can\'t be undone.';

  @override
  String get deleteAccountGoneTitle => 'What gets deleted';

  @override
  String get deleteAccountGoneAccount =>
      'Your account: email, name, username and date of birth';

  @override
  String get deleteAccountGoneBoards =>
      'Boards where you\'re the only member, with everything on them';

  @override
  String get deleteAccountGoneDrafts => 'Unsaved drafts on this device';

  @override
  String get deleteAccountStaysTitle => 'What stays';

  @override
  String get deleteAccountStaysBoards =>
      'Boards you share with others. The ones you own go to another member';

  @override
  String get deleteAccountStaysStrokes =>
      'Your drawings and notes on shared boards, without your name';

  @override
  String get deleteAccountContinue => 'Continue';

  @override
  String get deleteAccountConfirmTitle => 'Confirm deletion';

  @override
  String get deleteAccountConfirmMessage =>
      'To delete your account for good, type your username:';

  @override
  String get deleteAccountConfirmButton => 'Delete my account';

  @override
  String get deleteAccountInProgress => 'Deleting your account';

  @override
  String get deleteAccountDone => 'Your account has been deleted.';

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

  @override
  String get boardActiveJustNow => 'Just now';

  @override
  String boardActiveMinutesAgo(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count minutes ago',
      one: '1 minute ago',
    );
    return '$_temp0';
  }

  @override
  String boardActiveHoursAgo(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count hours ago',
      one: '1 hour ago',
    );
    return '$_temp0';
  }

  @override
  String boardActiveDaysAgo(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count days ago',
      one: '1 day ago',
    );
    return '$_temp0';
  }

  @override
  String get myBoardsEmptyTitle => 'No active boards yet';

  @override
  String get myBoardsEmptyMessage =>
      'Create a new board or join your friends with a code.';

  @override
  String get myBoardsError => 'Couldn\'t load your boards.';

  @override
  String get myBoardsLoading => 'Loading your boards';

  @override
  String get boardTypeFree => 'Free';

  @override
  String get boardTypeFreeDescription =>
      'An open canvas to draw on together, any way you like.';

  @override
  String get boardTypeScrapbook => 'Scrapbook';

  @override
  String get boardTypeScrapbookDescription =>
      'A private board for your photos, notes and drawings.';

  @override
  String get boardTypeChallenge => 'Challenge';

  @override
  String get boardTypeChallengeDescription =>
      'Everyone draws the same theme. May the best idea win!';

  @override
  String get soonBadge => 'Coming soon';

  @override
  String get createBoardSubtitle =>
      'Pick how you\'ll draw, then invite your friends.';

  @override
  String get boardTypeLabel => 'Board type';

  @override
  String get boardTitleLabel => 'Board name';

  @override
  String get boardTitleShuffle => 'Suggest another name';

  @override
  String boardTitleIdea(String index) {
    String _temp0 = intl.Intl.selectLogic(index, {
      '0': 'Cats in space',
      '1': 'Summer sketches',
      '2': 'Dream city',
      '3': 'Color garden',
      '4': 'Under the sea',
      '5': 'Cute monsters',
      '6': 'Trip to the moon',
      '7': 'Friends\' doodles',
      '8': 'Candy world',
      'other': 'Happy dinosaurs',
    });
    return '$_temp0';
  }

  @override
  String get errorBoardTitleEmpty => 'Give your board a name.';

  @override
  String errorBoardTitleTooLong(int max) {
    return 'The board name can\'t be longer than $max characters.';
  }

  @override
  String get playersLabel => 'Players';

  @override
  String playersCount(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count players',
      one: '1 player',
    );
    return '$_temp0';
  }

  @override
  String get visibilityLabel => 'Privacy';

  @override
  String get visibilityPrivate => 'Private';

  @override
  String get visibilityPublic => 'Public';

  @override
  String get visibilityPrivateHint => 'Only people with the code can join.';

  @override
  String get visibilityPublicHint =>
      'Anyone can join it through “Random join”.';

  @override
  String get boardInfoVoice => 'Voice chat is only available in private rooms.';

  @override
  String boardInfoExpiry(int days) {
    String _temp0 = intl.Intl.pluralLogic(
      days,
      locale: localeName,
      other: 'Rooms end automatically after $days days of inactivity.',
      one: 'Rooms end automatically after 1 day of inactivity.',
    );
    return '$_temp0';
  }

  @override
  String get createBoardSubmit => 'Create board';

  @override
  String get joinCodeHeading => 'Enter the board code';

  @override
  String get joinCodeMessage =>
      'Ask your friends for the 8-character code of their board. Older 6-character codes still work.';

  @override
  String get joinCodeFieldLabel => 'Board code';

  @override
  String get joinCodeHelper => 'English letters and numbers';

  @override
  String get joinCodePaste => 'Paste';

  @override
  String get joinCodeSubmit => 'Join';

  @override
  String get quickMatchSearching => 'Finding a room for you…';

  @override
  String get quickMatchEmptyTitle => 'No open rooms right now';

  @override
  String get quickMatchEmptyMessage =>
      'Create a public board and others can join you.';

  @override
  String get quickMatchCreatePublic => 'Create a public board';

  @override
  String get boardCodeLabel => 'Code';

  @override
  String get copyCode => 'Copy code';

  @override
  String get codeCopied => 'Code copied.';

  @override
  String get shareBoard => 'Share';

  @override
  String boardShareText(String title, String code) {
    return 'Join me on “$title” in Doodle Rooms! Code: $code';
  }

  @override
  String boardSeats(int count, int max) {
    return '$count of $max';
  }

  @override
  String get membersTitle => 'Members';

  @override
  String get adminBadge => 'Admin';

  @override
  String memberYou(String name) {
    return '$name (you)';
  }

  @override
  String memberAdminLabel(String name) {
    return '$name, admin';
  }

  @override
  String get roomMenuLabel => 'Board options';

  @override
  String get leaveBoard => 'Leave board';

  @override
  String get leaveBoardConfirmTitle => 'Leave this board?';

  @override
  String get leaveBoardConfirmMessage =>
      'You can come back with the code while the board is active.';

  @override
  String get leaveBoardConfirm => 'Leave';

  @override
  String get cancel => 'Cancel';

  @override
  String get manageMembers => 'Manage members';

  @override
  String memberActionsLabel(String name) {
    return 'Options for $name';
  }

  @override
  String get promoteMember => 'Make admin';

  @override
  String promoteConfirmTitle(String name) {
    return 'Make $name an admin?';
  }

  @override
  String get promoteConfirmMessage =>
      'Admins can manage the members of the board.';

  @override
  String get promoteConfirm => 'Make admin';

  @override
  String get removeMember => 'Remove from board';

  @override
  String removeConfirmTitle(String name) {
    return 'Remove $name?';
  }

  @override
  String get removeConfirmMessage =>
      'They can join again only if they have the code.';

  @override
  String get removeConfirm => 'Remove';

  @override
  String get roomNotFound =>
      'This board doesn\'t exist, or you\'re no longer a member.';

  @override
  String get roomLoadError => 'Couldn\'t open this board.';

  @override
  String get backToHome => 'Back to home';

  @override
  String get boardErrorProfileRequired =>
      'Finish setting up your account first.';

  @override
  String get boardErrorInvalidTitle =>
      'This name can\'t be used. Try another one.';

  @override
  String get boardErrorInvalidSettings =>
      'Check the board settings and try again.';

  @override
  String get boardErrorTypeNotAvailable =>
      'This board type isn\'t available yet.';

  @override
  String boardErrorTooManyBoards(int max) {
    return 'You\'ve reached the limit of $max active boards. Leave one to create a new one.';
  }

  @override
  String get boardErrorNotFound =>
      'We couldn\'t find a board with this code. Check it and try again.';

  @override
  String get boardErrorFull => 'This board is full.';

  @override
  String get boardErrorClosed => 'This board has ended and can\'t be joined.';

  @override
  String boardErrorTooManyAttempts(int minutes) {
    String _temp0 = intl.Intl.pluralLogic(
      minutes,
      locale: localeName,
      other: '$minutes minutes',
      one: '1 minute',
    );
    return 'Too many failed attempts. Try again in $_temp0.';
  }

  @override
  String get boardErrorNotAMember =>
      'You\'re no longer a member of this board.';

  @override
  String removedFromBoard(String title) {
    return 'You\'re no longer a member of “$title”.';
  }

  @override
  String get boardErrorNotAdmin => 'Only admins can do this.';

  @override
  String get boardErrorMemberNotFound =>
      'This member is no longer on the board.';

  @override
  String get boardErrorCannotRemoveSelf =>
      'You can\'t remove yourself. Use “Leave board” instead.';

  @override
  String get myBoardsEmptyAction => 'Start your first board';

  @override
  String get canvasLabel => 'Drawing canvas';

  @override
  String get canvasLoading => 'Loading the drawing…';

  @override
  String get canvasLoadError => 'Couldn\'t load the drawing.';

  @override
  String get toolPen => 'Pen';

  @override
  String get toolMarker => 'Marker';

  @override
  String get toolEraser => 'Eraser';

  @override
  String get undo => 'Undo';

  @override
  String get redo => 'Redo';

  @override
  String get brushSize => 'Brush size';

  @override
  String get colorBlack => 'Black';

  @override
  String get colorWhite => 'White';

  @override
  String get colorRed => 'Red';

  @override
  String get colorPink => 'Pink';

  @override
  String get colorOrange => 'Orange';

  @override
  String get colorMustard => 'Mustard';

  @override
  String get colorTeal => 'Teal';

  @override
  String get colorLavender => 'Lavender';

  @override
  String get colorPurple => 'Purple';

  @override
  String get customColor => 'Custom color';

  @override
  String get colorPickerTitle => 'Pick a color';

  @override
  String get colorPickerHue => 'Hue';

  @override
  String get colorPickerShade => 'Brightness and saturation';

  @override
  String get colorPickerDone => 'Done';

  @override
  String get saveDrawing => 'Save';

  @override
  String saveDrawingLabel(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Save, $count unsaved strokes',
      one: 'Save, 1 unsaved stroke',
      zero: 'Save, everything is saved',
    );
    return '$_temp0';
  }

  @override
  String get savingDrawing => 'Saving…';

  @override
  String get drawingSaved => 'Saved.';

  @override
  String get saveFailedOffline =>
      'Couldn\'t save: no connection. Your drawing is still here, try again.';

  @override
  String get boardErrorStrokeLimit =>
      'This board is full of drawings and can\'t take any more.';

  @override
  String get boardErrorInvalidDrawing =>
      'Something went wrong with this drawing. Try again.';

  @override
  String get draftBanner => 'Unsaved draft';

  @override
  String get draftBannerDismiss => 'Hide';

  @override
  String get leaveUnsavedTitle => 'You have an unsaved drawing';

  @override
  String get leaveUnsavedMessage =>
      'Save it to the board, keep it as a draft on this device, or discard it.';

  @override
  String get leaveKeepDraft => 'Keep as draft';

  @override
  String get leaveDiscard => 'Discard';

  @override
  String get finishVote => 'Vote to finish';

  @override
  String get finishCancelVote => 'Withdraw my vote';

  @override
  String finishVoteProgress(int votes, int members) {
    return '$votes/$members to finish';
  }

  @override
  String finishVoteProgressLabel(int votes, int members) {
    return '$votes of $members members voted to finish the board';
  }

  @override
  String get finishConfirmTitle => 'Finish this board?';

  @override
  String get finishConfirmMessage =>
      'The board finishes when more than half of its members vote. After that, nobody can draw on it.';

  @override
  String get finishConfirm => 'Vote';

  @override
  String get finishSaveFirstTitle => 'Save your drawing first';

  @override
  String get finishSaveFirstMessage =>
      'Unsaved strokes are lost when the board finishes.';

  @override
  String get finishSaveAndContinue => 'Save and continue';

  @override
  String get finishVoteRecorded => 'Your vote is in.';

  @override
  String get finishVoteWithdrawn => 'Your vote was withdrawn.';

  @override
  String get boardFinishedBanner => 'This board has finished';

  @override
  String get boardFinishedTitle => 'Board finished!';

  @override
  String get boardFinishedMessage =>
      'Great teamwork. You\'ll find it under Finished boards in your profile.';

  @override
  String get boardFinishedView => 'View drawing';

  @override
  String get liveReconnecting => 'Reconnecting…';

  @override
  String memberOnlineLabel(String name) {
    return '$name, in the room';
  }

  @override
  String memberOfflineLabel(String name) {
    return '$name, not in the room';
  }

  @override
  String get finishedBoardsTitle => 'Finished boards';

  @override
  String get finishedBoardsEmpty =>
      'Boards you finish with friends will show up here.';

  @override
  String get finishedBoardsError => 'Couldn\'t load your finished boards.';

  @override
  String get finishedBoardsLoading => 'Loading finished boards';

  @override
  String get finishedBoardsMore => 'Show more';

  @override
  String finishedOn(DateTime date) {
    final intl.DateFormat dateDateFormat = intl.DateFormat.yMMMd(localeName);
    final String dateString = dateDateFormat.format(date);

    return 'Finished $dateString';
  }

  @override
  String get practiceCardTitle => 'Practice canvas';

  @override
  String get practiceCardSubtitle => 'Try drawing on your own';

  @override
  String get practiceScreenTitle => 'Practice canvas';

  @override
  String get practiceGuestBanner => 'Like it? Sign up to draw with friends';

  @override
  String get practiceSignUp => 'Sign up';

  @override
  String get practiceClear => 'Clear';

  @override
  String get practiceClearTitle => 'Clear the canvas?';

  @override
  String get practiceClearMessage => 'Everything you drew here will be erased.';

  @override
  String get practiceLeaveTitle => 'Leave the practice canvas?';

  @override
  String get practiceLeaveMessage => 'Your drawing will be cleared.';

  @override
  String get practiceLeaveConfirm => 'Leave';

  @override
  String get closeScreen => 'Close';

  @override
  String get tipsShow => 'Show tips';

  @override
  String get tipsNext => 'Next';

  @override
  String get tipsSkip => 'Skip';

  @override
  String get tipsDone => 'Got it';

  @override
  String tipsStepOf(int step, int total) {
    return 'Tip $step of $total';
  }

  @override
  String get tipRoomCode => 'Share the code to invite your friends';

  @override
  String get tipToolbar => 'Pick your tool and color, then draw';

  @override
  String get tipSave =>
      'Save your drawing to keep it on the board. Anything unsaved stays a draft.';

  @override
  String get tipMenu => 'Vote here to finish the board together';

  @override
  String get voiceTitle => 'Voice';

  @override
  String get voicePublicNote => 'Voice is available in private rooms only';

  @override
  String get voiceJoin => 'Join voice';

  @override
  String get voiceJoining => 'Joining voice…';

  @override
  String get voiceLeave => 'Leave voice';

  @override
  String get voiceMicTurnOn => 'Turn on microphone';

  @override
  String get voiceMicTurnOff => 'Turn off microphone';

  @override
  String get voiceDeafen => 'Mute all voices';

  @override
  String get voiceUndeafen => 'Unmute voices';

  @override
  String get voiceOpenPanel => 'Voice settings';

  @override
  String get voiceReconnecting => 'Reconnecting voice…';

  @override
  String get voiceDropped => 'Voice paused while you were away';

  @override
  String get voiceRejoin => 'Rejoin voice';

  @override
  String get voiceSpeaking => 'Speaking';

  @override
  String get voiceMicOn => 'Mic on';

  @override
  String get voiceMicOff => 'Mic off';

  @override
  String get voiceMutedForYou => 'Muted for you';

  @override
  String get voiceLocalNote => 'Muting and volume changes only affect you';

  @override
  String get voicePermissionTitle => 'Microphone access needed';

  @override
  String get voicePermissionMessage =>
      'To talk with your friends, allow Doodle Rooms to use the microphone in your device settings. You can still listen without it.';

  @override
  String get voiceOpenSettings => 'Open settings';

  @override
  String get voiceNotNow => 'Not now';

  @override
  String get voiceFailureNotAuthenticated => 'Sign in again to use voice.';

  @override
  String get voiceFailureNotAMember =>
      'You\'re no longer a member of this board.';

  @override
  String get voiceFailureBoardClosed => 'This board has closed.';

  @override
  String get voiceFailureRateLimited =>
      'Too many attempts. Wait a minute and try again.';

  @override
  String get voiceFailureNetwork =>
      'Couldn\'t connect. Check your internet and try again.';

  @override
  String get voiceFailureUnknown =>
      'Voice isn\'t available right now. Try again.';

  @override
  String voiceInCount(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count in voice',
      one: '1 in voice',
      zero: 'No one in voice',
    );
    return '$_temp0';
  }

  @override
  String voiceYou(String name) {
    return '$name (you)';
  }

  @override
  String voiceVolumeOf(String name) {
    return 'Volume of $name';
  }

  @override
  String voiceMuteMember(String name) {
    return 'Mute $name for you';
  }

  @override
  String voiceUnmuteMember(String name) {
    return 'Unmute $name';
  }

  @override
  String memberSpeakingLabel(String name) {
    return '$name, speaking';
  }

  @override
  String get visibilityScrapbookNote =>
      'Scrapbooks are always private: only people with the code can join.';

  @override
  String get deleteAccountGonePhotos => 'Photos you added to scrapbooks';

  @override
  String get scrapbookModeDraw => 'Draw';

  @override
  String get scrapbookModeArrange => 'Photos & notes';

  @override
  String get scrapbookHint =>
      'Drag an item to move it. Use two fingers to resize or turn it.';

  @override
  String get scrapbookLoadFailed => 'Couldn\'t load the photos and notes.';

  @override
  String get addFromGallery => 'Gallery';

  @override
  String get addFromCamera => 'Camera';

  @override
  String get addNote => 'Note';

  @override
  String get photoPreparing => 'Preparing the photo…';

  @override
  String get photoSourceFailed => 'Couldn\'t open the photo. Try again.';

  @override
  String get photoUnreadable =>
      'This file can\'t be used as a photo. Choose another one.';

  @override
  String get cameraRationaleTitle => 'Use the camera';

  @override
  String get cameraRationaleMessage =>
      'The app needs the camera permission to take a photo for your board. The camera is used only when you choose to take a photo.';

  @override
  String get cameraRationaleContinue => 'Continue';

  @override
  String get cameraDenied =>
      'Camera access was not allowed. You can pick a photo from the gallery instead.';

  @override
  String get cameraBlockedTitle => 'Camera access is off';

  @override
  String get cameraBlockedMessage =>
      'To take photos, allow the camera in the app settings.';

  @override
  String get noteTitleNew => 'New note';

  @override
  String get noteTitleEdit => 'Edit note';

  @override
  String get noteHint => 'Write something…';

  @override
  String get noteSizeSmall => 'Small';

  @override
  String get noteSizeMedium => 'Medium';

  @override
  String get noteSizeLarge => 'Large';

  @override
  String get notePaper => 'Paper background';

  @override
  String get noteAdd => 'Add';

  @override
  String get noteSave => 'Save';

  @override
  String get itemToFront => 'Bring to front';

  @override
  String get itemToBack => 'Send to back';

  @override
  String get itemDelete => 'Delete item';

  @override
  String get itemDeleteTitle => 'Delete this item?';

  @override
  String get itemDeleteMessage =>
      'It disappears from the board for everyone. This can\'t be undone.';

  @override
  String get itemDeleteConfirm => 'Delete';

  @override
  String get itemDiscard => 'Discard';

  @override
  String get itemSaving => 'Adding…';

  @override
  String itemHeldBy(String name) {
    return '$name is moving this item right now.';
  }

  @override
  String get itemPhoto => 'Photo';

  @override
  String itemPhotoBy(String name) {
    return 'Photo by $name';
  }

  @override
  String itemNote(String text) {
    return 'Note: $text';
  }

  @override
  String get leaveAddingTitle => 'Still adding';

  @override
  String get leaveAddingMessage =>
      'If you leave now, photos or notes that haven\'t finished uploading won\'t be added.';

  @override
  String get leaveAddingConfirm => 'Leave';

  @override
  String get shareAsImage => 'Share as image';

  @override
  String get shareAsImageFailed => 'Couldn\'t create the picture. Try again.';

  @override
  String get shareAsImageMissing =>
      'Some photos couldn\'t be loaded. Check your connection and try again.';

  @override
  String boardErrorItemLimit(int max) {
    return 'This board is full: $max items at most.';
  }

  @override
  String boardErrorImageLimit(int max) {
    return 'This board has the most photos it can hold ($max).';
  }

  @override
  String get boardErrorInvalidItem => 'This item couldn\'t be saved.';

  @override
  String get boardErrorItemGone => 'This item was deleted.';

  @override
  String get boardErrorNotItemAuthor =>
      'Only the person who added this item can change it.';

  @override
  String get boardErrorUploadRefused =>
      'Couldn\'t upload the photo. Try again.';
}
