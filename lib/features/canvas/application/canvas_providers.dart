import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../auth/application/auth_providers.dart';
import '../data/draft_store.dart';
import '../data/strokes_repository.dart';

final strokesRepositoryProvider = Provider<StrokesRepository>(
  (ref) => SupabaseStrokesRepository(ref.watch(supabaseClientProvider)),
);

final draftStoreProvider = Provider<DraftStore>((ref) => FileDraftStore());
