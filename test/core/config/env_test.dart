import 'package:doodle_rooms/core/config/env.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  List<String> validate({
    String url = 'https://abc.supabase.co',
    String key = 'sb_publishable_x',
    String google = '123-abc.apps.googleusercontent.com',
  }) => Env.validate(
    supabaseUrl: url,
    supabasePublishableKey: key,
    googleWebClientId: google,
  );

  test('a complete configuration has no problems', () {
    expect(validate(), isEmpty);
  });

  test('a missing Google web client ID is reported', () {
    expect(validate(google: ' '), ['GOOGLE_WEB_CLIENT_ID is missing.']);
  });

  test('a malformed Google web client ID is reported', () {
    expect(validate(google: 'my-client-secret'), [
      contains('GOOGLE_WEB_CLIENT_ID does not look like an OAuth client ID'),
    ]);
  });

  test('all problems are listed together', () {
    expect(validate(url: '', key: '', google: ''), hasLength(3));
  });
}
