import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../auth/application/auth_providers.dart';
import '../data/board_channel.dart';
import 'live_diagnostics.dart';

/// What each open room's live connection is doing, for its diagnostics
/// sheet.
final liveDiagnosticsProvider = Provider<LiveDiagnosticsRegistry>(
  (ref) => LiveDiagnosticsRegistry(),
);

/// Opens a board's live channel. Replaced by a fake in tests.
final boardChannelFactoryProvider = Provider<BoardChannelFactory>((ref) {
  final links = SupabaseRealtimeLinks(ref.watch(supabaseClientProvider));
  final diagnostics = ref.watch(liveDiagnosticsProvider);
  return ({required boardId, required userId}) => SupabaseBoardChannel(
    links,
    boardId: boardId,
    userId: userId,
    diagnostics: diagnostics.of(boardId),
  );
});
