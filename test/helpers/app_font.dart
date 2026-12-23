import 'package:flutter/services.dart';

/// Loads the font of the app. The one of widget tests has letters as wide as
/// they are high, so texts take much more room than on a phone.
Future<void> loadAppFont() {
  final font = FontLoader('ReadexPro');
  for (final weight in ['Regular', 'Medium', 'SemiBold', 'Bold']) {
    font.addFont(rootBundle.load('assets/fonts/ReadexPro-$weight.ttf'));
  }
  return font.load();
}
