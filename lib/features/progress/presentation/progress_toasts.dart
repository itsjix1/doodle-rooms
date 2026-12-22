import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/router/app_router.dart';
import '../../../core/router/app_routes.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_radius.dart';
import '../../../l10n/app_localizations.dart';
import '../../auth/application/auth_providers.dart';
import '../application/progress_providers.dart';
import '../domain/progress.dart';
import 'progress_messages.dart';

/// What a toast says.
class _Toast {
  const _Toast({this.level, this.achievements = const []});

  final int? level;
  final List<AchievementProgress> achievements;
}

/// Says over the whole app that the user reached a level or unlocked an
/// achievement.
///
/// The server knows what the user was told, on whatever device: each is shown
/// once and then marked there. Should that fail, this device does not repeat
/// it as long as the app runs.
class ProgressToasts extends ConsumerStatefulWidget {
  const ProgressToasts({super.key, required this.child});

  final Widget child;

  static const Duration duration = Duration(seconds: 4);

  @override
  ConsumerState<ProgressToasts> createState() => _ProgressToastsState();
}

class _ProgressToastsState extends ConsumerState<ProgressToasts> {
  final List<_Toast> _waiting = [];
  _Toast? _current;
  Timer? _timer;

  /// What was shown, for whom.
  String? _userId;
  int _shownLevel = 0;
  final Set<String> _shownAchievements = {};

  @override
  void initState() {
    super.initState();
    ref.listenManual(progressProvider, (_, next) {
      if (next.isLoading) return;
      _onProgress(next.value);
    }, fireImmediately: true);
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  void _onProgress(Progress? progress) {
    final userId = ref.read(authUserIdProvider);
    if (progress == null || userId != _userId) {
      _userId = progress == null ? null : userId;
      _shownLevel = 0;
      _shownAchievements.clear();
      _waiting.clear();
      _timer?.cancel();
      if (_current != null) setState(() => _current = null);
      if (progress == null) return;
    }

    final level = switch (progress.newLevel) {
      final level? when level > _shownLevel => level,
      _ => null,
    };
    final achievements = [
      for (final a in progress.newAchievements)
        if (_shownAchievements.add(a.id)) a,
    ];
    if (level == null && achievements.isEmpty) return;
    if (level != null) {
      _shownLevel = level;
      _waiting.add(_Toast(level: level));
    }
    if (achievements.isNotEmpty) {
      _waiting.add(_Toast(achievements: achievements));
    }
    if (_current == null) _next();
  }

  void _next() {
    _timer?.cancel();
    if (!mounted) return;
    setState(() => _current = _waiting.isEmpty ? null : _waiting.removeAt(0));
    final toast = _current;
    if (toast == null) return;
    _timer = Timer(ProgressToasts.duration, _next);
    ref
        .read(progressRepositoryProvider)
        .markSeen(
          level: toast.level,
          achievementIds: [for (final a in toast.achievements) a.id],
        )
        .ignore();
  }

  void _open() {
    _waiting.clear();
    _next();
    final router = ref.read(routerProvider);
    if (router.state.matchedLocation != AppRoutes.achievements) {
      router.push(AppRoutes.achievements);
    }
  }

  @override
  Widget build(BuildContext context) {
    final toast = _current;
    return Stack(
      children: [
        widget.child,
        if (toast != null)
          Positioned(
            top: MediaQuery.paddingOf(context).top + 8,
            left: 16,
            right: 16,
            child: Center(
              child: _ToastCard(
                key: ObjectKey(toast),
                toast: toast,
                onTap: _open,
              ),
            ),
          ),
      ],
    );
  }
}

class _ToastCard extends StatelessWidget {
  const _ToastCard({super.key, required this.toast, required this.onTap});

  final _Toast toast;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final (icon, text) = switch (toast) {
      _Toast(level: final level?) => (
        achievementIcon('level'),
        l10n.toastLevelUp(level),
      ),
      _Toast(achievements: [final only]) => (
        achievementIcon(only.achievement.icon),
        l10n.toastAchievement(l10n.textOf(only.achievement.title)),
      ),
      _ => (
        achievementIcon('challenge'),
        l10n.toastAchievements(toast.achievements.length),
      ),
    };
    return TweenAnimationBuilder<double>(
      tween: Tween(begin: 0, end: 1),
      duration: MediaQuery.disableAnimationsOf(context)
          ? Duration.zero
          : const Duration(milliseconds: 250),
      curve: Curves.easeOut,
      builder: (context, t, child) => Opacity(
        opacity: t,
        child: Transform.translate(
          offset: Offset(0, -16 * (1 - t)),
          child: child,
        ),
      ),
      child: Semantics(
        liveRegion: true,
        button: true,
        child: Material(
          color: AppColors.ink,
          elevation: 6,
          borderRadius: AppRadius.mdAll,
          clipBehavior: Clip.antiAlias,
          child: InkWell(
            onTap: onTap,
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  CircleAvatar(
                    radius: 18,
                    backgroundColor: AppColors.mustard,
                    child: Icon(icon, size: 20, color: AppColors.ink),
                  ),
                  const SizedBox(width: 12),
                  Flexible(
                    child: Text(
                      text,
                      style: Theme.of(context).textTheme.titleSmall
                          ?.copyWith(color: AppColors.white),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
