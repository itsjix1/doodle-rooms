/// Build-time configuration passed with `--dart-define-from-file=env.json`.
///
/// See `env.example.json` for the expected keys.
abstract final class Env {
  static const String supabaseUrlKey = 'SUPABASE_URL';
  static const String supabasePublishableKeyKey = 'SUPABASE_PUBLISHABLE_KEY';
  static const String googleWebClientIdKey = 'GOOGLE_WEB_CLIENT_ID';

  static const String supabaseUrl = String.fromEnvironment(supabaseUrlKey);
  static const String supabasePublishableKey = String.fromEnvironment(
    supabasePublishableKeyKey,
  );

  /// OAuth client ID of the Google Cloud "Web application" client. Used as
  /// the server client ID for native Google sign-in, so the ID token is
  /// issued for the client that Supabase checks.
  static const String googleWebClientId = String.fromEnvironment(
    googleWebClientIdKey,
  );

  static const String _googleClientIdSuffix = '.apps.googleusercontent.com';

  /// Human-readable problems with the configuration; empty when valid.
  static List<String> get problems => validate(
    supabaseUrl: supabaseUrl,
    supabasePublishableKey: supabasePublishableKey,
    googleWebClientId: googleWebClientId,
  );

  static List<String> validate({
    required String supabaseUrl,
    required String supabasePublishableKey,
    required String googleWebClientId,
  }) {
    final problems = <String>[];
    final url = supabaseUrl.trim();
    if (url.isEmpty) {
      problems.add('$supabaseUrlKey is missing.');
    } else {
      final uri = Uri.tryParse(url);
      final valid =
          uri != null &&
          (uri.scheme == 'https' || uri.scheme == 'http') &&
          uri.host.isNotEmpty;
      if (!valid) {
        problems.add('$supabaseUrlKey is not a valid http(s) URL.');
      }
    }
    if (supabasePublishableKey.trim().isEmpty) {
      problems.add('$supabasePublishableKeyKey is missing.');
    }
    final googleClientId = googleWebClientId.trim();
    if (googleClientId.isEmpty) {
      problems.add('$googleWebClientIdKey is missing.');
    } else if (!googleClientId.endsWith(_googleClientIdSuffix)) {
      problems.add(
        '$googleWebClientIdKey does not look like an OAuth client ID '
        '(it should end with $_googleClientIdSuffix).',
      );
    }
    return problems;
  }
}
