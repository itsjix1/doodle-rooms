import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../core/config/links.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../../l10n/app_localizations.dart';
import '../../application/community_providers.dart';

/// Opens the community rules in the browser. When that fails, the address is
/// shown to copy: a message at the bottom would be under the sheet.
class RulesLink extends ConsumerStatefulWidget {
  const RulesLink({super.key});

  @override
  ConsumerState<RulesLink> createState() => _RulesLinkState();
}

class _RulesLinkState extends ConsumerState<RulesLink> {
  bool _failed = false;

  Uri get _url =>
      AppLinks.communityRules(Localizations.localeOf(context).languageCode);

  Future<void> _open() async {
    final opened = await ref.read(openLinkProvider)(_url);
    if (mounted) setState(() => _failed = !opened);
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final small = Theme.of(context).textTheme.bodySmall
        ?.copyWith(color: AppColors.mutedText);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        Semantics(
          link: true,
          child: TextButton.icon(
            onPressed: _open,
            icon: const Icon(Icons.open_in_new_rounded, size: 18),
            label: Text(l10n.communityRules),
          ),
        ),
        if (_failed) ...[
          Text(l10n.communityRulesFailed, style: small),
          SelectableText(
            _url.toString(),
            textDirection: TextDirection.ltr,
            style: small,
          ),
        ],
      ],
    );
  }
}
