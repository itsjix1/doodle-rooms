import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../l10n/app_localizations.dart';
import '../../../auth/application/auth_providers.dart';
import '../../../auth/domain/account.dart';

/// Shows [builder] to users with an email and a password. The others are told
/// that Google manages these.
class EmailAccountOnly extends ConsumerWidget {
  const EmailAccountOnly({super.key, required this.builder});

  final Widget Function(BuildContext context, Account account) builder;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    return switch (ref.watch(accountProvider)) {
      AsyncValue(:final value?) when value.hasPassword => builder(
        context,
        value,
      ),
      AsyncValue(value: _?) => Text(l10n.accountManagedByGoogle),
      AsyncValue(hasError: true, isLoading: false) => Column(
        children: [
          Text(l10n.accountLoadFailed, textAlign: TextAlign.center),
          const SizedBox(height: 8),
          OutlinedButton(
            onPressed: () => ref.invalidate(accountProvider),
            child: Text(l10n.retry),
          ),
        ],
      ),
      _ => const Center(child: CircularProgressIndicator()),
    };
  }
}
