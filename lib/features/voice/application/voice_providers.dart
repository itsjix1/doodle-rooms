import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../auth/application/auth_providers.dart';
import '../data/livekit_voice_room.dart';
import '../data/mic_permission.dart';
import '../data/voice_room.dart';
import '../data/voice_token_repository.dart';

final voiceTokenRepositoryProvider = Provider<VoiceTokenRepository>(
  (ref) => SupabaseVoiceTokenRepository(ref.watch(supabaseClientProvider)),
);

/// Creates the room of each voice connection. Replaced by a fake in tests.
final voiceRoomFactoryProvider = Provider<VoiceRoomFactory>(
  (ref) => LiveKitVoiceRoom.new,
);

final micPermissionProvider = Provider<MicPermission>(
  (ref) => const PlatformMicPermission(),
);
