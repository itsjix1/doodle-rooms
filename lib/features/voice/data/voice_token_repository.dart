import 'dart:async';
import 'dart:io';

import 'package:http/http.dart' show ClientException;
import 'package:supabase_flutter/supabase_flutter.dart';

import '../domain/voice_failure.dart';

/// What the app needs to join a board's voice room.
class VoiceCredentials {
  const VoiceCredentials({required this.token, required this.url});

  /// LiveKit access token, valid for one hour to connect.
  final String token;

  /// LiveKit server URL.
  final String url;
}

/// Gets voice tokens from the "voice-token" Edge Function.
abstract interface class VoiceTokenRepository {
  /// Throws [VoiceFailureException].
  Future<VoiceCredentials> fetchToken(String boardId);
}

class SupabaseVoiceTokenRepository implements VoiceTokenRepository {
  SupabaseVoiceTokenRepository(this._client);

  final SupabaseClient _client;

  static const String functionName = 'voice-token';

  @override
  Future<VoiceCredentials> fetchToken(String boardId) async {
    final FunctionResponse response;
    try {
      response = await _client.functions.invoke(
        functionName,
        body: {'board_id': boardId},
      );
    } catch (error) {
      throw VoiceFailureException(voiceFailureOf(error));
    }
    return credentialsFrom(response.data);
  }
}

/// The credentials in the function's answer.
VoiceCredentials credentialsFrom(Object? data) {
  if (data case {'token': final String token, 'url': final String url}
      when token.isNotEmpty && url.isNotEmpty) {
    return VoiceCredentials(token: token, url: url);
  }
  throw const VoiceFailureException(VoiceFailure.unknown);
}

/// The [VoiceFailure] for an error thrown while asking for a token.
VoiceFailure voiceFailureOf(Object error) => switch (error) {
  VoiceFailureException(:final failure) => failure,
  // No response at all.
  FunctionsFetchException() ||
  SocketException() ||
  TimeoutException() ||
  ClientException() => VoiceFailure.network,
  FunctionException(:final status, :final details) => switch (details) {
    {'error': final String code} => voiceFailureFromCode(code),
    _ when status == 401 => VoiceFailure.notAuthenticated,
    _ => VoiceFailure.unknown,
  },
  _ => VoiceFailure.unknown,
};
