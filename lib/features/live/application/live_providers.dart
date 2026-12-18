import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../auth/application/auth_providers.dart';
import '../data/board_channel.dart';

/// Opens a board's live channel. Replaced by a fake in tests.
final boardChannelFactoryProvider = Provider<BoardChannelFactory>((ref) {
  final client = ref.watch(supabaseClientProvider);
  return ({required boardId, required userId}) =>
      SupabaseBoardChannel(client, boardId: boardId, userId: userId);
});
