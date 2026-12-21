import 'package:flutter/foundation.dart';

import 'auth_validators.dart';

/// The private side of the signed-in user, for the account screens only.
@immutable
class Account {
  const Account({
    required this.email,
    required this.hasPassword,
    required this.birthDate,
    this.pendingEmail,
    this.usernameChangedAt,
  });

  final String email;

  /// The address the user asked to change to, until it is confirmed.
  final String? pendingEmail;

  /// False for accounts that only sign in with Google: their email and
  /// password are not ours to change.
  final bool hasPassword;

  /// A calendar date.
  final DateTime birthDate;
  final DateTime? usernameChangedAt;

  /// When the username can be changed again; null when it can be now.
  DateTime? nextUsernameChange(DateTime now) {
    final next = usernameChangedAt?.add(kUsernameCooldown);
    return next != null && next.isAfter(now) ? next.toLocal() : null;
  }
}
