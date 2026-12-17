import 'dart:convert';
import 'dart:math';

import 'package:crypto/crypto.dart';
import 'package:flutter/foundation.dart';
import 'package:google_sign_in/google_sign_in.dart';

/// What a successful Google sign-in hands over to Supabase.
@immutable
class GoogleIdCredential {
  const GoogleIdCredential({
    required this.idToken,
    required this.rawNonce,
    this.accessToken,
  });

  final String idToken;

  /// The unhashed nonce. Google put its SHA-256 hash in [idToken]; Supabase
  /// hashes this value again and checks that they match.
  final String rawNonce;

  /// Only present when Google grants it without showing more UI.
  final String? accessToken;
}

/// Native Google sign-in (the system account picker), returning an ID token.
abstract interface class GoogleAuthClient {
  /// Shows the Google account picker. Returns null when the user cancels.
  /// Throws [GoogleSignInException] on any other failure.
  Future<GoogleIdCredential?> signIn();

  /// Forgets the chosen Google account, so the account picker shows again
  /// next time.
  Future<void> signOut();
}

/// [GoogleAuthClient] backed by the google_sign_in package (Credential
/// Manager on Android).
///
/// Nonce: google_sign_in only takes a nonce in [GoogleSignIn.initialize],
/// which may be called once per app process. A random raw nonce is created
/// for that call; Google receives its SHA-256 hex digest and puts it in
/// every ID token it issues to this process, and Supabase receives the raw
/// value with each token. The raw nonce never leaves memory, so an ID token
/// captured elsewhere cannot be exchanged for a session.
class NativeGoogleAuthClient implements GoogleAuthClient {
  NativeGoogleAuthClient({
    required this.serverClientId,
    GoogleSignIn? googleSignIn,
    String? rawNonce,
  }) : _googleSignIn = googleSignIn ?? GoogleSignIn.instance,
       _rawNonce = rawNonce ?? generateRawNonce();

  /// Client ID of the Google Cloud "Web application" OAuth client.
  final String serverClientId;

  final GoogleSignIn _googleSignIn;
  final String _rawNonce;
  Future<void>? _initialization;

  /// Scopes Supabase reads the user's name, email and picture from.
  static const List<String> _scopes = ['openid', 'email', 'profile'];

  Future<void> _ensureInitialized() {
    return _initialization ??= _googleSignIn
        .initialize(serverClientId: serverClientId, nonce: hashNonce(_rawNonce))
        .catchError((Object error, StackTrace stackTrace) {
          // Allow a later attempt to initialize again.
          _initialization = null;
          Error.throwWithStackTrace(error, stackTrace);
        });
  }

  @override
  Future<GoogleIdCredential?> signIn() async {
    await _ensureInitialized();

    final GoogleSignInAccount account;
    try {
      account = await _googleSignIn.authenticate(scopeHint: _scopes);
    } on GoogleSignInException catch (error) {
      if (error.code == GoogleSignInExceptionCode.canceled) return null;
      rethrow;
    }

    final idToken = account.authentication.idToken;
    if (idToken == null || idToken.isEmpty) {
      throw const GoogleSignInException(
        code: GoogleSignInExceptionCode.unknownError,
        description: 'Google returned no ID token.',
      );
    }

    return GoogleIdCredential(
      idToken: idToken,
      rawNonce: _rawNonce,
      accessToken: await _accessTokenIfGranted(account),
    );
  }

  /// The access token for [_scopes] if Google grants it without asking the
  /// user again. Supabase does not need it, so any failure is ignored.
  Future<String?> _accessTokenIfGranted(GoogleSignInAccount account) async {
    try {
      final authorization = await account.authorizationClient
          .authorizationForScopes(_scopes);
      return authorization?.accessToken;
    } catch (_) {
      return null;
    }
  }

  @override
  Future<void> signOut() async {
    await _ensureInitialized();
    await _googleSignIn.signOut();
  }
}

/// A random nonce: 32 bytes from a secure source, base64url without padding.
String generateRawNonce({Random? random}) {
  final source = random ?? Random.secure();
  final bytes = List<int>.generate(32, (_) => source.nextInt(256));
  return base64UrlEncode(bytes).replaceAll('=', '');
}

/// SHA-256 of [rawNonce] as lowercase hex, the form Supabase compares with
/// the `nonce` claim of the ID token.
String hashNonce(String rawNonce) =>
    sha256.convert(utf8.encode(rawNonce)).toString();
