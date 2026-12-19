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

  /// Takes [userId] out of the voice room of [boardId]. For admins of the
  /// board, after removing that member. Throws [VoiceFailureException].
  Future<void> kick({required String boardId, required String userId});
}

class SupabaseVoiceTokenRepository implements VoiceTokenRepository {
  SupabaseVoiceTokenRepository(this._client);

  final SupabaseClient _client;

  static const String functionName = 'voice-token';

  @override
  Future<VoiceCredentials> fetchToken(String boardId) async =>
      credentialsFrom(await _invoke({'board_id': boardId}));

  @override
  Future<void> kick({required String boardId, required String userId}) async {
    final data = await _invoke({
      'action': 'kick',
      'board_id': boardId,
      'user_id': userId,
    });
    if (data case {'removed': true}) return;
    throw const VoiceFailureException(VoiceFailure.unknown);
  }

  Future<Object?> _invoke(Map<String, dynamic> body) async {
    try {
      final response = await _client.functions.invoke(functionName, body: body);
      return response.data;
    } catch (error) {
      throw VoiceFailureException(voiceFailureOf(error));
    }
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
