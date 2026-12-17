/// Build-time configuration passed with `--dart-define-from-file=env.json`.
///
/// See `env.example.json` for the expected keys.
abstract final class Env {
  static const String supabaseUrlKey = 'SUPABASE_URL';
  static const String supabasePublishableKeyKey = 'SUPABASE_PUBLISHABLE_KEY';

  static const String supabaseUrl = String.fromEnvironment(supabaseUrlKey);
  static const String supabasePublishableKey = String.fromEnvironment(
    supabasePublishableKeyKey,
  );

  /// Human-readable problems with the configuration; empty when valid.
  static List<String> get problems => validate(
    supabaseUrl: supabaseUrl,
    supabasePublishableKey: supabasePublishableKey,
  );

  static List<String> validate({
    required String supabaseUrl,
    required String supabasePublishableKey,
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
    return problems;
  }
}
