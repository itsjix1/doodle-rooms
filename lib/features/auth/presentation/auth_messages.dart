import '../../../l10n/app_localizations.dart';
import '../domain/auth_failure.dart';
import '../domain/auth_validators.dart';

/// Localized text for auth failures and validation errors.
extension AuthMessages on AppLocalizations {
  String authFailureMessage(AuthFailure failure) => switch (failure) {
    AuthFailure.invalidCredentials => authErrorInvalidCredentials,
    AuthFailure.emailNotConfirmed => authErrorEmailNotConfirmed,
    AuthFailure.emailAlreadyRegistered => authErrorEmailAlreadyRegistered,
    AuthFailure.usernameTaken => usernameTaken,
    AuthFailure.weakPassword => authErrorWeakPassword,
    AuthFailure.samePassword => authErrorSamePassword,
    AuthFailure.invalidOrExpiredCode => authErrorInvalidCode,
    AuthFailure.invalidEmail => authErrorInvalidEmail,
    AuthFailure.tooManyRequests => authErrorTooManyRequests,
    AuthFailure.signUpRejected => authErrorSignUpRejected,
    AuthFailure.signUpDisabled => authErrorSignUpDisabled,
    AuthFailure.googleSignInFailed => authErrorGoogleSignInFailed,
    AuthFailure.invalidUsername => errorUsernameInvalid,
    AuthFailure.invalidDisplayName => authErrorInvalidDisplayName,
    AuthFailure.invalidBirthDate => authErrorInvalidBirthDate,
    AuthFailure.tooYoung => errorTooYoung(kMinimumAge),
    AuthFailure.profileAlreadyExists => authErrorProfileAlreadyExists,
    AuthFailure.usernameCooldown => errorUsernameCooldown,
    AuthFailure.wrongCurrentPassword => errorCurrentPassword,
    AuthFailure.avatarTooLarge => avatarTooDetailed,
    AuthFailure.notSignedIn => authErrorNotSignedIn,
    AuthFailure.network => authErrorNetwork,
    AuthFailure.unknown => authErrorUnknown,
  };

  String? displayNameErrorText(DisplayNameError? error) => switch (error) {
    null => null,
    DisplayNameError.empty => errorDisplayNameEmpty,
    DisplayNameError.tooLong => errorDisplayNameTooLong(kDisplayNameMaxLength),
  };

  String? usernameErrorText(UsernameError? error) => switch (error) {
    null => null,
    UsernameError.empty => errorUsernameEmpty,
    UsernameError.tooShort => errorUsernameTooShort(kUsernameMinLength),
    UsernameError.tooLong => errorUsernameTooLong(kUsernameMaxLength),
    UsernameError.invalidCharacters => errorUsernameInvalid,
  };

  String? emailErrorText(EmailError? error) => switch (error) {
    null => null,
    EmailError.empty => errorEmailEmpty,
    EmailError.invalid => errorEmailInvalid,
  };

  String? passwordErrorText(PasswordError? error) => switch (error) {
    null => null,
    PasswordError.empty => errorPasswordEmpty,
    PasswordError.tooShort => errorPasswordTooShort(kPasswordMinLength),
  };

  String? birthDateErrorText(BirthDateError? error) => switch (error) {
    null => null,
    BirthDateError.missing => errorBirthDateMissing,
    BirthDateError.inFuture => errorBirthDateInFuture,
    BirthDateError.tooYoung => errorTooYoung(kMinimumAge),
  };

  String? otpErrorText(OtpError? error) => switch (error) {
    null => null,
    OtpError.invalid => errorOtpInvalid,
  };
}

/// Error for anything caught from the auth repository.
AuthFailure failureOf(Object error) =>
    error is AuthFailureException ? error.failure : AuthFailure.unknown;
