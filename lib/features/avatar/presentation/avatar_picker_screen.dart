import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/router/app_routes.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/widgets/task_scaffold.dart';
import '../../../l10n/app_localizations.dart';
import '../../auth/application/auth_providers.dart';
import '../../auth/domain/auth_failure.dart';
import '../../auth/domain/profile.dart';
import '../../auth/presentation/auth_messages.dart';
import '../../auth/presentation/widgets/form_error_banner.dart';
import '../../auth/presentation/widgets/loading_button.dart';
import '../domain/avatar.dart';
import '../domain/avatar_preset.dart';
import 'avatar_names.dart';
import 'avatar_view.dart';

/// Picks the user's picture: one of the app's, a drawing of their own, or
/// only their initial.
class AvatarPickerScreen extends ConsumerStatefulWidget {
  const AvatarPickerScreen({super.key});

  @override
  ConsumerState<AvatarPickerScreen> createState() => _AvatarPickerScreenState();
}

class _AvatarPickerScreenState extends ConsumerState<AvatarPickerScreen> {
  /// What was tapped here; null until something is.
  Avatar? _picked;
  bool _saving = false;
  AuthFailure? _failure;

  void _pick(Avatar avatar) => setState(() {
    _picked = avatar;
    _failure = null;
  });

  Future<void> _save(Avatar avatar) async {
    final l10n = AppLocalizations.of(context);
    final messenger = ScaffoldMessenger.of(context);
    setState(() {
      _saving = true;
      _failure = null;
    });
    try {
      await ref.read(authRepositoryProvider).setAvatar(avatar);
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _saving = false;
        _failure = failureOf(error);
      });
      return;
    }
    if (!mounted) return;
    ref.invalidate(currentProfileProvider);
    messenger
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(l10n.accountSaved)));
    closeTask(context);
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final textTheme = Theme.of(context).textTheme;
    final profile = ref.watch(currentProfileProvider).value;
    // Back from saving a drawing: that is the picture now.
    ref.listen(currentProfileProvider.select((p) => p.value?.avatar), (_, _) {
      setState(() => _picked = null);
    });
    if (profile == null) {
      return TaskScaffold(
        title: l10n.avatarTitle,
        body: const Center(child: CircularProgressIndicator()),
      );
    }
    final shown = _picked ?? profile.avatar;
    final changed = shown != profile.avatar;

    return TaskScaffold(
      title: l10n.avatarTitle,
      bottomAction: LoadingButton(
        label: l10n.accountSave,
        loading: _saving,
        onPressed: changed ? () => _save(shown) : null,
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(20, 8, 20, 24),
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 480),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Center(
                  child: Semantics(
                    image: true,
                    label: l10n.profileAvatarLabel(profile.displayName),
                    excludeSemantics: true,
                    child: AvatarView(
                      avatar: shown,
                      color: profile.avatarColor,
                      name: profile.displayName,
                      size: 120,
                      border: Border.all(color: AppColors.surface, width: 3),
                    ),
                  ),
                ),
                const SizedBox(height: 16),
                Center(
                  child: FilledButton.icon(
                    onPressed: _saving
                        ? null
                        : () => context.push(AppRoutes.avatarDrawing),
                    icon: const Icon(Icons.brush_rounded),
                    label: Text(
                      profile.avatar.kind == AvatarKind.drawn
                          ? l10n.avatarRedraw
                          : l10n.avatarDraw,
                    ),
                  ),
                ),
                if (_failure case final failure?) ...[
                  const SizedBox(height: 16),
                  FormErrorBanner(message: l10n.authFailureMessage(failure)),
                ],
                const SizedBox(height: 24),
                Semantics(
                  header: true,
                  child: Text(l10n.avatarPickOne, style: textTheme.titleMedium),
                ),
                const SizedBox(height: 12),
                AvatarGrid(
                  selected: shown,
                  profile: profile,
                  onPicked: _saving ? null : _pick,
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// The choice without a picture, then every picture of the app.
class AvatarGrid extends StatelessWidget {
  const AvatarGrid({
    super.key,
    required this.selected,
    required this.profile,
    required this.onPicked,
  });

  final Avatar selected;
  final Profile profile;
  final ValueChanged<Avatar>? onPicked;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    return GridView.extent(
      maxCrossAxisExtent: 84,
      mainAxisSpacing: 10,
      crossAxisSpacing: 10,
      shrinkWrap: true,
      physics: const NeverScrollableScrollPhysics(),
      children: [
        for (final avatar in [
          Avatar.none,
          for (final preset in AvatarPreset.values) Avatar.preset(preset),
        ])
          _Choice(
            avatar: avatar,
            label: switch (avatar.preset) {
              final preset? => l10n.avatarPresetName(preset),
              null => l10n.avatarNone,
            },
            profile: profile,
            selected: avatar == selected,
            onTap: onPicked == null ? null : () => onPicked!(avatar),
          ),
      ],
    );
  }
}

class _Choice extends StatelessWidget {
  const _Choice({
    required this.avatar,
    required this.label,
    required this.profile,
    required this.selected,
    required this.onTap,
  });

  final Avatar avatar;
  final String label;
  final Profile profile;
  final bool selected;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) => Semantics(
    button: true,
    selected: selected,
    label: label,
    excludeSemantics: true,
    child: InkResponse(
      onTap: onTap,
      child: LayoutBuilder(
        builder: (context, constraints) => AnimatedContainer(
          duration: const Duration(milliseconds: 160),
          padding: const EdgeInsets.all(3),
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            border: Border.all(
              color: selected ? AppColors.ink : Colors.transparent,
              width: 3,
            ),
          ),
          child: AvatarView(
            avatar: avatar,
            color: profile.avatarColor,
            name: profile.displayName,
            size: constraints.maxWidth - 12,
          ),
        ),
      ),
    ),
  );
}
