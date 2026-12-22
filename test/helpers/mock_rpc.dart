import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

/// A server that answers every RPC with [answer], and remembers the calls.
class MockRpc {
  MockRpc() {
    client = SupabaseClient(
      'https://example.supabase.co',
      'key',
      authOptions: const AuthClientOptions(autoRefreshToken: false),
      httpClient: MockClient((request) async {
        final params = request.body.isEmpty ? null : jsonDecode(request.body);
        calls.add((
          function: request.url.pathSegments.last,
          params: params as Map<String, dynamic>? ?? const {},
        ));
        return http.Response.bytes(
          utf8.encode(jsonEncode(answer)),
          status,
          request: request,
          headers: {'content-type': 'application/json'},
        );
      }),
    );
    addTearDown(client.dispose);
  }

  late final SupabaseClient client;
  final List<({String function, Map<String, dynamic> params})> calls = [];
  Object? answer;
  int status = 200;

  /// The next answers are an error of the database.
  void fail(String code, {String? details}) {
    status = 400;
    answer = {
      'code': 'P0001',
      'message': code,
      'details': details,
      'hint': null,
    };
  }
}
