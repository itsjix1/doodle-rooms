import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../auth/application/auth_providers.dart';
import '../data/challenge_repository.dart';

final challengeRepositoryProvider = Provider<ChallengeRepository>(
  (ref) => SupabaseChallengeRepository(ref.watch(supabaseClientProvider)),
);
