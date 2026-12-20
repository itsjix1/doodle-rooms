/// Pages of the website the app links to.
abstract final class AppLinks {
  static const String _site = 'https://itsjix1.github.io/doodle-rooms';

  /// What may be published in the community, in Arabic or English.
  static Uri communityRules(String languageCode) => Uri.parse(
    languageCode == 'ar'
        ? '$_site/community-rules.html'
        : '$_site/en/community-rules.html',
  );
}
