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
  String notificationsUnreadLabel(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Notifications, $count new',
      one: 'Notifications, 1 new',
    );
    return '$_temp0';
  }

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
      'Draw one idea against the clock: together, or each on your own.';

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
      '9': 'Happy dinosaurs',
      '10': 'Ghost café',
      '11': 'Whispering forest',
      '12': 'Cloud pirates',
      '13': 'Museum of odd things',
      '14': 'Midnight train',
      '15': 'Island without a map',
      '16': 'Robot learns to dance',
      '17': 'Raining stars',
      '18': 'Fox and umbrella',
      '19': 'Treehouse',
      '20': 'Mushroom party',
      '21': 'Secrets of the old drawer',
      '22': 'Planet market',
      '23': 'Dragon afraid of fire',
      '24': 'Messages in a bottle',
      '25': 'Upside-down city',
      '26': 'Penguin club',
      '27': 'Sleepless night',
      '28': 'Wizards\' library',
      '29': 'Whale in the sky',
      '30': 'Fancy frogs',
      '31': 'Kitchen heroes',
      '32': 'Portal to somewhere',
      '33': 'Tea with a monster',
      '34': 'Paper desert',
      '35': 'Turtle race',
      '36': 'Sunset colors',
      '37': 'Planet of lazy cats',
      '38': 'Boundless imagination',
      'other': 'Last page of the notebook',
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
  String get toolShapes => 'Shapes';

  @override
  String toolShapesWithShape(String shape) {
    return 'Shapes, $shape';
  }

  @override
  String get shapeFreehand => 'Freehand';

  @override
  String get shapeLine => 'Straight line';

  @override
  String get shapeArrow => 'Arrow';

  @override
  String get shapeRectangle => 'Rectangle';

  @override
  String get shapeSquare => 'Square';

  @override
  String get shapeRounded => 'Rounded rectangle';

  @override
  String get shapeCircle => 'Circle';

  @override
  String get shapeEllipse => 'Ellipse';

  @override
  String get shapeHexagon => 'Hexagon';

  @override
  String get shapeBubble => 'Speech bubble';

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
  String get pickColorFromDrawing => 'Pick a color from the drawing';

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
  String get deleteAccountGonePosts =>
      'Drawings you published: they are withdrawn from the community';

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

  @override
  String get challengeModeLabel => 'How do you want to play?';

  @override
  String get challengeModeTeam => 'Team';

  @override
  String get challengeModeTeamHint =>
      'Everyone draws the idea together on one canvas.';

  @override
  String get challengeModeVersus => 'Versus';

  @override
  String get challengeModeVersusHint =>
      'Everyone draws the idea alone. Then you reveal the drawings and give badges.';

  @override
  String get challengeTimeLabel => 'Time per round';

  @override
  String challengeMinutes(int minutes) {
    return '$minutes min';
  }

  @override
  String challengeRound(int number) {
    return 'Round $number';
  }

  @override
  String get challengePickTitle => 'What shall we draw?';

  @override
  String get moodEerie => 'Cute & eerie';

  @override
  String get moodCozy => 'Cozy forest';

  @override
  String get moodNostalgic => 'Quiet nostalgia';

  @override
  String get moodTwist => 'Challenge';

  @override
  String get challengeOwnIdeaTag => 'Own idea';

  @override
  String challengeAddedBy(String name) {
    return 'Added by $name';
  }

  @override
  String get challengeChangeIdea => 'Change idea by vote';

  @override
  String challengeVotes(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count votes',
      one: '1 vote',
      zero: 'No votes yet',
    );
    return '$_temp0';
  }

  @override
  String get challengeVote => 'Vote';

  @override
  String get challengeVoted => 'Your vote';

  @override
  String get challengeTieNote =>
      'The idea with the most votes wins. With a tie, the one added first.';

  @override
  String challengeIdeasFull(int max) {
    return 'This round has $max ideas, the most it can have.';
  }

  @override
  String get challengeAddIdeaTitle => 'Add an idea to vote for';

  @override
  String get challengeAnyMood => 'Any mood';

  @override
  String get challengeDrawCard => 'Draw a random card';

  @override
  String get challengeWriteIdea => 'Or write your own idea';

  @override
  String get challengeIdeaHint => 'e.g. A cat playing the piano';

  @override
  String get challengeAddIdea => 'Add my idea';

  @override
  String get challengeNoIdeas => 'There is no idea yet. Add one to start.';

  @override
  String get challengeReady => 'I\'m ready';

  @override
  String get challengeNotReady => 'Not ready yet';

  @override
  String challengeReadyCount(int ready, int members) {
    return '$ready of $members ready';
  }

  @override
  String get challengeStart => 'Start now';

  @override
  String get challengeStartsWhenReady =>
      'The round starts when everyone is ready.';

  @override
  String get challengeNeedsMembers =>
      'A round needs at least 2 members. Share the code to invite someone.';

  @override
  String get challengeSettings => 'Round settings';

  @override
  String get challengeSettingsSave => 'Save settings';

  @override
  String get challengeSettingsNote =>
      'After a change everyone confirms again that they are ready.';

  @override
  String challengeTimeLeftLabel(int minutes, int seconds) {
    return 'Time left: $minutes min $seconds s';
  }

  @override
  String get challengeOneMinuteLeft => 'One minute left';

  @override
  String get challengeTenSecondsLeft => '10 seconds left';

  @override
  String get challengeTimeOver => 'Time\'s up!';

  @override
  String get challengeTimeOverMessage => 'Saving the last strokes…';

  @override
  String challengeMoreTime(int minutes) {
    return '+$minutes min';
  }

  @override
  String challengeMoreTimeLabel(int minutes, int votes, int members) {
    return 'Vote for $minutes more minutes. $votes of $members voted.';
  }

  @override
  String challengeMoreTimeAdded(int minutes) {
    return '$minutes more minutes!';
  }

  @override
  String challengeDrawingNow(int count, String names) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$names are drawing…',
      one: '$names is drawing…',
    );
    return '$_temp0';
  }

  @override
  String get challengeSecret => 'Nobody sees your drawing before the reveal.';

  @override
  String get challengeRevealTeam => 'Look what you made!';

  @override
  String get challengeRevealVersus => 'The big reveal!';

  @override
  String get challengeArtError => 'Couldn\'t load the drawings.';

  @override
  String get challengeNoDrawings => 'Nobody drew anything this time.';

  @override
  String get challengeYourDrawing => 'Your drawing';

  @override
  String challengeDrawingOf(String name) {
    return '$name\'s drawing';
  }

  @override
  String get challengeTeamDrawing => 'Everyone\'s drawing';

  @override
  String get formerMember => 'Former member';

  @override
  String get badgeCreative => 'Most creative';

  @override
  String get badgeColors => 'Best colors';

  @override
  String get badgeFunny => 'Made me laugh';

  @override
  String get badgeClosest => 'Closest to the idea';

  @override
  String get challengeBadgesHint =>
      'Give each badge once, to any drawing but your own. It stays there.';

  @override
  String get challengeGiveBadge => 'Give a badge';

  @override
  String challengeGiveBadgeTitle(String name) {
    return 'A badge for $name';
  }

  @override
  String get challengeBadgeHere => 'You gave it to this drawing';

  @override
  String get challengeBadgeElsewhere => 'You gave it to another drawing';

  @override
  String get challengeNewRound => 'New round';

  @override
  String challengeNewRoundOpen(int number) {
    return 'Open round $number';
  }

  @override
  String get challengeWaitAdmin => 'An admin can open the next round.';

  @override
  String challengeLastRound(int max) {
    return 'That was the last round: a board has $max at most.';
  }

  @override
  String get challengeRounds => 'All rounds';

  @override
  String get challengeRoundsEmpty =>
      'No rounds yet. They show up here after their reveal.';

  @override
  String get challengeRoundsError => 'Couldn\'t load the rounds';

  @override
  String get challengeLoadError => 'Couldn\'t load the challenge';

  @override
  String get tipChallengeIdea =>
      'This is the idea you\'ll draw. The one with the most votes wins';

  @override
  String get tipChallengeChange =>
      'Want something else? Add an idea and vote for it';

  @override
  String get tipChallengeReady =>
      'Tap here when you\'re ready. The clock starts once everyone is';

  @override
  String get tipChallengeMenu =>
      'Earlier rounds are in here, and so is the vote to finish the board';

  @override
  String get boardErrorRoundMoved =>
      'The round has moved on. This is how it stands now.';

  @override
  String get boardErrorRoundTimeOver =>
      'Your last strokes didn\'t arrive in time.';

  @override
  String get boardErrorNoPrompt => 'No ideas left here. Try another mood.';

  @override
  String boardErrorInvalidIdea(int max) {
    return 'This idea can\'t be used. Write up to $max characters.';
  }

  @override
  String get boardErrorExtension =>
      'You can ask for more time once per round, in its last 2 minutes.';

  @override
  String get boardErrorBadgeGiven =>
      'You already gave this badge to another drawing.';

  @override
  String get communityNewest => 'Newest';

  @override
  String get communityTop => 'Top this week';

  @override
  String get communityEmptyNewest => 'Nothing here yet';

  @override
  String get communityEmptyNewestMessage =>
      'Finish a board or a challenge round, then publish it for everyone to see.';

  @override
  String get communityEmptyTop => 'No favourites this week yet';

  @override
  String get communityEmptyTopMessage =>
      'React to a drawing you like and it will show up here.';

  @override
  String get communityError => 'Couldn\'t load the drawings';

  @override
  String get communityLoading => 'Loading the drawings';

  @override
  String get communityMyPosts => 'My posts';

  @override
  String get communityMyPostsEmpty => 'No posts of yours yet';

  @override
  String get communityMyPostsEmptyMessage =>
      'Boards and drawings you had a part in show up here once they are published.';

  @override
  String get communityKindBoard => 'Shared board';

  @override
  String get communityKindTeam => 'Team drawing';

  @override
  String get communityKindVersus => 'Versus drawing';

  @override
  String communityBy(String names) {
    return 'By $names';
  }

  @override
  String get communityArtistSeparator => ', ';

  @override
  String communityOtherArtists(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count other artists',
      one: 'Another artist',
    );
    return '$_temp0';
  }

  @override
  String communityPostLabel(String kind, String artists) {
    return '$kind. $artists';
  }

  @override
  String get communityPostMenu => 'More options';

  @override
  String communityReactionsTotal(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count reactions',
      one: '1 reaction',
      zero: 'No reactions yet',
    );
    return '$_temp0';
  }

  @override
  String get reactionLove => 'Love it';

  @override
  String get reactionCreative => 'Creative';

  @override
  String get reactionFunny => 'Funny';

  @override
  String get reactionCute => 'Cute';

  @override
  String get communityHide => 'Hide for me';

  @override
  String get communityHidden => 'Hidden. You won\'t see it again.';

  @override
  String get communityReport => 'Report';

  @override
  String get communityReportTitle => 'What\'s wrong with it?';

  @override
  String get communityReportNote =>
      'The artists won\'t know who reported it. You won\'t see this post again.';

  @override
  String get reportInappropriate => 'Inappropriate content';

  @override
  String get reportHateful => 'Hateful or bullying';

  @override
  String get reportPersonalInfo => 'Shows personal information';

  @override
  String get reportSpam => 'Spam';

  @override
  String get reportOther => 'Something else';

  @override
  String get communityReportSend => 'Send report';

  @override
  String get communityReported => 'Thanks, we\'ll look into it.';

  @override
  String get communityRules => 'Community rules';

  @override
  String get communityRulesFailed =>
      'Couldn\'t open the browser. The rules are here:';

  @override
  String get communityPublish => 'Publish to the community';

  @override
  String get communityPublishTitle => 'Publish to the community?';

  @override
  String get communityPublishWhat =>
      'Everyone can see the drawing, even without an account. The board\'s code stays private.';

  @override
  String get communityTitleLabel => 'Title of the drawing';

  @override
  String get communityTitleNote =>
      'Everybody in the community sees it. You can leave it empty.';

  @override
  String get communityTitleClear => 'Clear title';

  @override
  String get communityTitleAdd => 'Add a title';

  @override
  String get communityTitleAddNote =>
      'Everybody in the community sees it. It can\'t be changed afterwards.';

  @override
  String get communityTitleSave => 'Save';

  @override
  String get communityPublishOthers =>
      'Everyone who took part is told, and appears as “Another artist” unless they choose to show their own name.';

  @override
  String get communityPublishWithdrawTeam =>
      'Any of you can withdraw it at any time. After that it can\'t be published again.';

  @override
  String get communityPublishWithdrawOwn =>
      'You can withdraw it at any time. After that it can\'t be published again.';

  @override
  String get communityShowMyName => 'Show my name';

  @override
  String communityShownAs(String name) {
    return 'You appear as “$name”';
  }

  @override
  String get communityAnotherArtist => 'Another artist';

  @override
  String get communityPublishConfirm => 'Publish';

  @override
  String get communityStatusPublished => 'In the community';

  @override
  String get communityStatusHidden => 'Hidden until it\'s reviewed';

  @override
  String get communityStatusRemoved => 'Removed by moderation';

  @override
  String get communityStatusWithdrawn => 'Withdrawn';

  @override
  String get communityWithdraw => 'Withdraw';

  @override
  String get communityWithdrawNote =>
      'Withdrawing takes it off the community for good.';

  @override
  String get communityWithdrawConfirm =>
      'Withdrawing is permanent: nobody can publish this work again. Withdraw?';

  @override
  String get communityWithdrawn =>
      'Withdrawn. No one else can see it there now.';

  @override
  String get communityGone => 'This drawing is no longer in the community';

  @override
  String get inboxPublished => 'Your board was published to the community';

  @override
  String get inboxEmpty => 'No notifications yet';

  @override
  String get inboxEmptyMessage =>
      'We\'ll tell you here when someone publishes a board you drew on.';

  @override
  String get inboxError => 'Couldn\'t load the notifications';

  @override
  String get inboxNew => 'New';

  @override
  String get communityErrorNotPublishable => 'This can\'t be published.';

  @override
  String get communityErrorNotFinished =>
      'It can be published once it\'s finished.';

  @override
  String get communityErrorEmpty => 'There\'s nothing drawn on it yet.';

  @override
  String get communityErrorAlreadyPublished =>
      'It\'s already in the community.';

  @override
  String get communityErrorWithdrawn =>
      'It was withdrawn, so it can\'t be published again.';

  @override
  String communityErrorPublishLimit(int max, int hours) {
    String _temp0 = intl.Intl.pluralLogic(
      hours,
      locale: localeName,
      other: '$hours hours',
      one: '1 hour',
    );
    return 'You can publish $max a day. Try again in $_temp0.';
  }

  @override
  String get communityErrorBanned =>
      'Publishing and reporting are paused for your account.';

  @override
  String get communityErrorNotFound =>
      'This drawing is no longer in the community.';

  @override
  String get communityErrorTitle =>
      'A title can\'t be added to this drawing any more.';

  @override
  String get communityErrorNotCredited => 'You have no part in this drawing.';

  @override
  String get communityErrorOwnPost =>
      'You have a part in it: you can withdraw it instead.';

  @override
  String get communityErrorAlreadyReported =>
      'You already reported this drawing.';

  @override
  String communityErrorReportLimit(int max, int hours) {
    String _temp0 = intl.Intl.pluralLogic(
      hours,
      locale: localeName,
      other: '$hours hours',
      one: '1 hour',
    );
    return 'You can report $max a day. Try again in $_temp0.';
  }

  @override
  String memberLeftBoard(String name) {
    return '$name left';
  }

  @override
  String get diagnosticsTitle => 'Connection diagnostics';

  @override
  String get diagnosticsNote =>
      'For testing. Shows counts and states only: no names, messages or keys.';

  @override
  String get diagnosticsChannel => 'Live channel';

  @override
  String get diagnosticsJoins => 'Joins / new channels';

  @override
  String get diagnosticsReconnects => 'Reconnections and why';

  @override
  String get diagnosticsLastError => 'Last error';

  @override
  String get diagnosticsSent => 'Sent';

  @override
  String get diagnosticsReceived => 'Received';

  @override
  String get diagnosticsRate => 'A second: sent / received (most)';

  @override
  String get diagnosticsRoomRate =>
      'This room a second (the plan allows 100 for all rooms)';

  @override
  String get diagnosticsRepairs => 'Gaps / repairs asked for / answered';

  @override
  String get diagnosticsUnreadable => 'Unreadable messages';

  @override
  String get diagnosticsLastReceived => 'Last received';

  @override
  String get diagnosticsPresent => 'In the room (presence)';

  @override
  String get diagnosticsVoice => 'Voice';

  @override
  String get diagnosticsVoiceDrops => 'Voice reconnects / last drop';

  @override
  String get diagnosticsNone => 'none';

  @override
  String diagnosticsSecondsAgo(int seconds) {
    return '$seconds s ago';
  }

  @override
  String get diagnosticsCopy => 'Copy';

  @override
  String get diagnosticsCopied => 'Diagnostics copied';

  @override
  String get accountEdit => 'Edit account';

  @override
  String get accountTitle => 'Your account';

  @override
  String get accountChangePicture => 'Change picture';

  @override
  String get accountLoadFailed => 'Couldn\'t load your account details.';

  @override
  String get accountManagedByGoogle =>
      'Your email and password are managed by Google.';

  @override
  String get accountBirthDateNote =>
      'Can\'t be changed. Never shown to others.';

  @override
  String accountEmailPending(String email) {
    return 'Waiting for confirmation: $email';
  }

  @override
  String get accountSave => 'Save';

  @override
  String get accountSaved => 'Saved.';

  @override
  String get displayNameTitle => 'Display name';

  @override
  String get displayNameMessage => 'You can change it whenever you like.';

  @override
  String get usernameTitle => 'Username';

  @override
  String get usernameMessage =>
      'You can change it once every 30 days. Your old username becomes available to others.';

  @override
  String usernameNextChange(String date) {
    return 'You can change it again on $date.';
  }

  @override
  String get errorUsernameCooldown =>
      'You can change your username once every 30 days.';

  @override
  String get changeEmailTitle => 'Change email';

  @override
  String get changeEmailMessage =>
      'We\'ll send a code to your current email and another to the new one. Your email changes once you enter both.';

  @override
  String get changeEmailCurrent => 'Current email';

  @override
  String get changeEmailNew => 'New email';

  @override
  String get changeEmailSend => 'Send codes';

  @override
  String get changeEmailPending => 'New email, not confirmed yet:';

  @override
  String get changeEmailCodesMessage =>
      'Enter the code from each of the two emails, in any order. If you already confirmed one, enter the other.';

  @override
  String changeEmailCodeFor(String email) {
    return 'Code sent to $email';
  }

  @override
  String get changeEmailConfirmed => 'Confirmed';

  @override
  String get changeEmailOther => 'Now enter the code from the other email.';

  @override
  String get changeEmailDone => 'Your email has been changed.';

  @override
  String get changeEmailUseOther => 'Use a different new email';

  @override
  String get errorEmailSame => 'This is already your email.';

  @override
  String get errorEmailInUse => 'This email is already in use.';

  @override
  String get changePasswordTitle => 'Change password';

  @override
  String get changePasswordMessage => 'Your other devices will be signed out.';

  @override
  String get currentPasswordLabel => 'Current password';

  @override
  String get errorCurrentPassword => 'Your current password is incorrect.';

  @override
  String get avatarTitle => 'Your picture';

  @override
  String get avatarDraw => 'Draw your own';

  @override
  String get avatarRedraw => 'Edit your drawing';

  @override
  String get avatarNone => 'Just my initial';

  @override
  String get avatarPickOne => 'Or pick one';

  @override
  String get avatarEditorTitle => 'Draw your picture';

  @override
  String get avatarEditorHint => 'Others see what\'s inside the circle.';

  @override
  String get avatarCanvasLabel => 'Canvas for your picture';

  @override
  String get avatarTooDetailed =>
      'There\'s too much detail for a small picture. Undo a few strokes to save it.';

  @override
  String get avatarLeaveTitle => 'Leave without saving?';

  @override
  String get avatarLeaveMessage => 'Your changes to the drawing will be lost.';

  @override
  String get avatarClearMessage => 'Everything in the circle will be erased.';

  @override
  String get avatarPresetFaceSmile => 'Smiling face';

  @override
  String get avatarPresetFaceWink => 'Winking face';

  @override
  String get avatarPresetFaceLaugh => 'Laughing face';

  @override
  String get avatarPresetFaceCool => 'Face with sunglasses';

  @override
  String get avatarPresetFaceSleepy => 'Sleepy face';

  @override
  String get avatarPresetFaceSurprised => 'Surprised face';

  @override
  String get avatarPresetFaceShy => 'Shy face';

  @override
  String get avatarPresetFaceTongue => 'Face with its tongue out';

  @override
  String get avatarPresetCat => 'Cat';

  @override
  String get avatarPresetBear => 'Bear';

  @override
  String get avatarPresetBunny => 'Bunny';

  @override
  String get avatarPresetFox => 'Fox';

  @override
  String get avatarPresetPanda => 'Panda';

  @override
  String get avatarPresetFrog => 'Frog';

  @override
  String get avatarPresetChick => 'Chick';

  @override
  String get avatarPresetPenguin => 'Penguin';

  @override
  String get avatarPresetOwl => 'Owl';

  @override
  String get avatarPresetFish => 'Fish';

  @override
  String get avatarPresetStar => 'Star';

  @override
  String get avatarPresetHeart => 'Heart';

  @override
  String get avatarPresetFlower => 'Flower';

  @override
  String get avatarPresetSun => 'Sun';

  @override
  String get avatarPresetMoon => 'Moon';

  @override
  String get avatarPresetCloud => 'Cloud';

  @override
  String get deleteBoard => 'Delete for everyone';

  @override
  String get deleteBoardAskTitle => 'Ask everyone to delete this board?';

  @override
  String deleteBoardAskMessage(int days) {
    return 'It is deleted only if all members agree within $days days. Its drawings, photos and community posts are then gone for good.';
  }

  @override
  String get deleteBoardAskConfirm => 'Ask them';

  @override
  String get deleteBoardAloneTitle => 'Delete this board?';

  @override
  String get deleteBoardAloneMessage =>
      'You\'re its only member, so it is deleted right away. Its drawings, photos and community posts are gone for good.';

  @override
  String get deleteBoardConfirm => 'Delete';

  @override
  String get deletionAsked =>
      'Request sent. The board is deleted once everyone agrees.';

  @override
  String deletionBannerTitle(String name) {
    return '$name wants to delete this board for everyone';
  }

  @override
  String get deletionBannerTitleMine =>
      'You asked to delete this board for everyone';

  @override
  String get deletionBannerTitleUnknown => 'Delete this board for everyone?';

  @override
  String deletionProgress(int votes, int members, int days) {
    String _temp0 = intl.Intl.pluralLogic(
      days,
      locale: localeName,
      other: '$days days left',
      one: 'last day',
    );
    return '$votes of $members agreed · $_temp0';
  }

  @override
  String deletionAgreedLabel(String name) {
    return '$name agreed';
  }

  @override
  String deletionWaitingLabel(String name) {
    return '$name hasn\'t answered yet';
  }

  @override
  String get deletionYes => 'Yes, delete';

  @override
  String get deletionNo => 'No, keep it';

  @override
  String get deletionCancel => 'Cancel the request';

  @override
  String get deletionBannerCollapse => 'Show less';

  @override
  String get deletionBannerExpand => 'Show the votes';

  @override
  String get deletionYesConfirmTitle => 'Delete this board for everyone?';

  @override
  String get deletionYesConfirmMessage =>
      'Once all members agree, its drawings, photos and community posts are gone for good.';

  @override
  String get deletionYesConfirmLast =>
      'Everyone else agreed, so it is deleted right away. Its drawings, photos and community posts are gone for good.';

  @override
  String get deletionVoteRecorded =>
      'Your answer is in. The board is deleted once everyone agrees.';

  @override
  String get deletionCancelled => 'The request was cancelled. The board stays.';

  @override
  String get deletionBadgeVote => 'Vote on deleting';

  @override
  String get deletionBadgePending => 'Deletion pending';

  @override
  String get roomDeletedTitle => 'This board was deleted';

  @override
  String get roomDeletedMessage => 'All of its members agreed to delete it.';

  @override
  String boardDeletedNamed(String title) {
    return 'The board “$title” was deleted for everyone.';
  }

  @override
  String get leaveBoardDeletesMessage =>
      'Everyone else agreed to delete this board. If you leave now, it is deleted for everyone.';

  @override
  String removeMemberDeletesMessage(String name) {
    return 'Everyone else agreed to delete this board. If you remove $name now, it is deleted for everyone.';
  }

  @override
  String get hideBoard => 'Remove from my list';

  @override
  String get boardHidden => 'Removed from your list only.';

  @override
  String finishedBoardOptions(String title) {
    return 'Options for $title';
  }

  @override
  String get boardErrorStillLive =>
      'This board is still active. You can leave it instead.';

  @override
  String get boardErrorDeletionPending =>
      'Someone already asked to delete this board.';

  @override
  String boardErrorDeletionCooldown(int hours) {
    String _temp0 = intl.Intl.pluralLogic(
      hours,
      locale: localeName,
      other: '$hours hours',
      one: '1 hour',
    );
    return 'You asked a short while ago. You can ask again in $_temp0.';
  }

  @override
  String get boardErrorDeletionNotPending =>
      'The request was cancelled or has expired.';

  @override
  String get boardErrorBrushLocked =>
      'A line was drawn with a brush you haven\'t unlocked yet. Undo it to save the rest.';

  @override
  String get rewardErrorLocked => 'You haven\'t unlocked this yet.';

  @override
  String showcaseFull(int max) {
    return 'Your profile can show $max achievements. Take one off first.';
  }

  @override
  String get brushesTitle => 'Brushes';

  @override
  String get brushPlain => 'Plain line';

  @override
  String get brushDip => 'Dip pen';

  @override
  String get brushPencil => 'Pencil';

  @override
  String get brushDipSoft => 'Soft dip pen';

  @override
  String get brushSpray => 'Airbrush';

  @override
  String get brushStars => 'Stars';

  @override
  String toolPenWithBrush(String brush) {
    return 'Pen, $brush';
  }

  @override
  String rewardLockedLabel(String name, String how) {
    return '$name, locked. $how';
  }

  @override
  String unlockAtLevel(int level) {
    return 'Reach level $level';
  }

  @override
  String unlockByAchievement(String title) {
    return 'Achievement: $title';
  }

  @override
  String progressLevel(int level) {
    return 'Level $level';
  }

  @override
  String progressXp(int xp, int next) {
    return '$xp / $next XP';
  }

  @override
  String progressXpMissing(int count, int level) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count XP',
      one: '1 XP',
    );
    return '$_temp0 to level $level';
  }

  @override
  String get progressHow =>
      'You get points for finishing boards together, playing challenge rounds, publishing, and the reactions you receive. Each has a daily limit. Time spent in the app never counts.';

  @override
  String get progressError => 'Couldn\'t load your progress';

  @override
  String get achievementsTitle => 'Achievements';

  @override
  String achievementsCount(int unlocked, int total) {
    return '$unlocked of $total unlocked';
  }

  @override
  String achievementProgress(int progress, int threshold) {
    return '$progress / $threshold';
  }

  @override
  String get achievementUnlocked => 'Unlocked';

  @override
  String achievementReward(String name) {
    return 'Reward: $name';
  }

  @override
  String showcaseHint(int max) {
    return 'Tap the pin to show up to $max achievements on your profile.';
  }

  @override
  String showcaseAdd(String title) {
    return 'Show $title on your profile';
  }

  @override
  String showcaseRemove(String title) {
    return 'Take $title off your profile';
  }

  @override
  String get rewardsTitle => 'Rewards';

  @override
  String get rewardsHint => 'They change how things look and nothing else.';

  @override
  String get rewardFrames => 'Picture frames';

  @override
  String get rewardTitles => 'Titles';

  @override
  String get rewardNoFrame => 'No frame';

  @override
  String get rewardNoTitle => 'No title';

  @override
  String get rewardBrushesHint =>
      'To choose a brush while drawing, tap the pen again.';

  @override
  String toastLevelUp(int level) {
    return 'You reached level $level!';
  }

  @override
  String toastAchievement(String title) {
    return 'Achievement unlocked: $title';
  }

  @override
  String toastAchievements(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count achievements unlocked',
      one: '1 achievement unlocked',
    );
    return '$_temp0';
  }

  @override
  String get memberProfileError => 'Couldn\'t load this profile';

  @override
  String titleAfterName(String name, String title) {
    return '$name: $title';
  }

  @override
  String get titleCompany => 'First Spark';

  @override
  String get titleMargins => 'Quill of the margins';

  @override
  String get titleStar => 'Spotlight Stealer';

  @override
  String get titleColours => 'Colour Storm';

  @override
  String get titleGallery => 'Talk of the Gallery';

  @override
  String get titleMemories => 'Box of memories';

  @override
  String get titleTeam => 'Studio Legend';

  @override
  String get titleInk => 'Reign of Ink';

  @override
  String get dailyIdeaTitle => 'Idea of the day';

  @override
  String get dailyIdeaAlone => 'Draw it alone';

  @override
  String get dailyIdeaTogether => 'Draw it with others';

  @override
  String get dailyIdeaDismiss => 'Hide this idea';

  @override
  String boardIdeaLabel(String text) {
    return 'Idea: $text';
  }

  @override
  String get createIdeaSubtitle => 'A free canvas with the idea of the day.';

  @override
  String get ideaErrorNotAvailable =>
      'This idea is from an earlier day. Go back home for a newer one.';

  @override
  String get eventTab => 'Weekly event';

  @override
  String get eventThemeLabel => 'This week\'s theme';

  @override
  String eventDaysLeft(int days) {
    String _temp0 = intl.Intl.pluralLogic(
      days,
      locale: localeName,
      other: '$days days left',
      one: '1 day left',
    );
    return '$_temp0';
  }

  @override
  String eventHoursLeft(int hours) {
    String _temp0 = intl.Intl.pluralLogic(
      hours,
      locale: localeName,
      other: '$hours hours left',
      one: '1 hour left',
    );
    return '$_temp0';
  }

  @override
  String get eventLastHour => 'Less than an hour left';

  @override
  String get eventHowTo =>
      'Draw it on any board, then add it to the event when you publish.';

  @override
  String get eventEmpty => 'No drawings yet';

  @override
  String get eventEmptyMessage =>
      'Drawings people add to the event show up here.';

  @override
  String get eventNone => 'No event right now';

  @override
  String get eventNoneMessage => 'Come back later for a new theme.';

  @override
  String get eventError => 'Couldn\'t load the event';

  @override
  String get eventPast => 'Past events';

  @override
  String get eventPastEmpty => 'No past events yet';

  @override
  String get eventPastEmptyMessage =>
      'An event shows up here when its week is over.';

  @override
  String get eventPastError => 'Couldn\'t load the past events';

  @override
  String get eventPastMore => 'Show older ones';

  @override
  String eventWeeksAgo(int weeks) {
    String _temp0 = intl.Intl.pluralLogic(
      weeks,
      locale: localeName,
      other: '$weeks weeks ago',
      one: 'Last week',
    );
    return '$_temp0';
  }

  @override
  String get eventPublishSwitch => 'Add it to this week\'s event';

  @override
  String get eventErrorOver =>
      'This event is over. You can still publish without it.';

  @override
  String get friendsTitle => 'Friends';

  @override
  String friendsWaitingLabel(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Friends, $count waiting for an answer',
      one: 'Friends, 1 waiting for an answer',
    );
    return '$_temp0';
  }

  @override
  String get friendsError => 'Couldn\'t load your friends';

  @override
  String get friendsEmpty => 'No friends yet';

  @override
  String get friendsEmptyMessage =>
      'Search for someone by name or username, or open their profile on a board you share.';

  @override
  String get friendSearchLabel => 'Find someone';

  @override
  String get friendSearchHint => 'Username or name';

  @override
  String get friendSearchClear => 'Clear search';

  @override
  String get friendSearchAdd => 'Add';

  @override
  String get friendSearchFriend => 'Friend';

  @override
  String get friendSearchEmpty => 'Nobody found';

  @override
  String get friendSearchEmptyMessage =>
      'Check the spelling. Some people only come up for their full username.';

  @override
  String get friendSearchError => 'Couldn\'t search';

  @override
  String friendWithdrawTitle(String name) {
    return 'Withdraw your request to $name?';
  }

  @override
  String get friendWithdrawMessage => 'You can send a new one later.';

  @override
  String get friendWithdrawConfirm => 'Withdraw';

  @override
  String get discoverableQuestion =>
      'May others find you by searching your name?';

  @override
  String get discoverableQuestionNote =>
      'You can change this later in your account.';

  @override
  String get answerYes => 'Yes';

  @override
  String get answerNo => 'No';

  @override
  String get discoverableTitle => 'Show me in search';

  @override
  String get discoverableNote =>
      'Others can find you by your name or part of it. When this is off, people you have nothing to do with only find you by your full username, and see nothing else.';

  @override
  String get friendAdd => 'Add friend';

  @override
  String get friendRequestSent => 'Request sent';

  @override
  String get friendsNow => 'You\'re friends now.';

  @override
  String get friendSectionInvites => 'Board invites';

  @override
  String get friendSectionReceived => 'Requests';

  @override
  String get friendSectionSent => 'Waiting for an answer';

  @override
  String get friendSectionBlocked => 'Blocked';

  @override
  String get friendAccept => 'Accept';

  @override
  String get friendDecline => 'Decline';

  @override
  String get friendCancelRequest => 'Cancel request';

  @override
  String get friendRemove => 'Remove friend';

  @override
  String friendRemoveTitle(String name) {
    return 'Remove $name from your friends?';
  }

  @override
  String get friendRemoveMessage =>
      'They aren\'t told. You can send a new request later.';

  @override
  String get friendRemoveConfirm => 'Remove';

  @override
  String get friendBlock => 'Block';

  @override
  String friendBlockTitle(String name) {
    return 'Block $name?';
  }

  @override
  String get friendBlockMessage =>
      'You stop being friends, and neither of you can send the other requests or invites. Random join won\'t bring you together. They aren\'t told. Boards you already share stay as they are.';

  @override
  String get friendUnblock => 'Unblock';

  @override
  String friendBlocked(String name) {
    return '$name is blocked.';
  }

  @override
  String get friendIsFriend => 'You\'re friends';

  @override
  String friendMenuLabel(String name) {
    return 'Actions for $name';
  }

  @override
  String get inviteFriends => 'Invite friends';

  @override
  String get inviteSend => 'Invite';

  @override
  String get inviteSent => 'Invited';

  @override
  String get inviteInRoom => 'On this board';

  @override
  String get inviteNoFriends =>
      'Friends you add show up here, so you can invite them in one tap.';

  @override
  String inviteSheetNote(int days) {
    String _temp0 = intl.Intl.pluralLogic(
      days,
      locale: localeName,
      other: 'An invite ends after $days days, or with the board.',
      one: 'An invite ends after 1 day, or with the board.',
    );
    return '$_temp0';
  }

  @override
  String inviteFrom(String name) {
    return 'From $name';
  }

  @override
  String get inviteJoin => 'Join';

  @override
  String get friendErrorUnavailable =>
      'This user isn\'t available. Check the username.';

  @override
  String friendErrorLookups(int minutes) {
    String _temp0 = intl.Intl.pluralLogic(
      minutes,
      locale: localeName,
      other: '$minutes minutes',
      one: '1 minute',
    );
    return 'Too many names that were not found. Try again in $_temp0.';
  }

  @override
  String friendErrorSearches(int minutes) {
    String _temp0 = intl.Intl.pluralLogic(
      minutes,
      locale: localeName,
      other: '$minutes minutes',
      one: '1 minute',
    );
    return 'Too many searches. Try again in $_temp0.';
  }

  @override
  String friendErrorSearchesDay(int hours) {
    String _temp0 = intl.Intl.pluralLogic(
      hours,
      locale: localeName,
      other: '$hours hours',
      one: '1 hour',
    );
    return 'Too many searches today. Try again in $_temp0.';
  }

  @override
  String friendErrorRequestLimit(int max, int hours) {
    String _temp0 = intl.Intl.pluralLogic(
      hours,
      locale: localeName,
      other: '$hours hours',
      one: '1 hour',
    );
    return 'You can send $max requests a day. Try again in $_temp0.';
  }

  @override
  String get friendErrorSelf => 'This is your own username.';

  @override
  String get friendErrorAlready => 'You\'re already friends.';

  @override
  String get friendErrorBlocked => 'You blocked this user. Unblock them first.';

  @override
  String friendErrorLimit(int max) {
    return 'You have $max friends, which is the most possible.';
  }

  @override
  String get friendErrorLimitOther => 'They can\'t add more friends.';

  @override
  String get friendErrorRequestGone => 'This request is no longer there.';

  @override
  String get friendErrorNotFriends => 'You can only invite friends.';

  @override
  String get inviteErrorMember => 'Already on this board.';

  @override
  String get inviteErrorRemoved =>
      'An admin removed them from this board. Only an admin can invite them.';

  @override
  String get inviteErrorGone => 'This invite has ended.';

  @override
  String get titleWeeks => 'Never Misses a Week';

  @override
  String get framePencil => 'Shooting stars';

  @override
  String get frameDots => 'Little garden';

  @override
  String get framePetals => 'Almond blossom';

  @override
  String get frameSun => 'Shadow eyes';

  @override
  String get frameZigzag => 'Skull ring';

  @override
  String get frameScallop => 'Lace and bow';

  @override
  String get frameConfetti => 'Blue picnic';

  @override
  String get frameAurora => 'Star halo';

  @override
  String get frameBunting => 'Cat and wave';

  @override
  String get frameNight => 'Black wreath';

  @override
  String get frameRoses => 'Night roses';
}
