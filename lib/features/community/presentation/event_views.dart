import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/router/app_routes.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_radius.dart';
import '../../../core/widgets/pill_label.dart';
import '../../../core/widgets/placeholder_view.dart';
import '../../../core/widgets/task_scaffold.dart';
import '../../../l10n/app_localizations.dart';
import '../../auth/application/auth_providers.dart';
import '../../boards/presentation/board_messages.dart';
import '../../progress/presentation/progress_messages.dart';
import '../application/community_providers.dart';
import '../data/community_repository.dart';
import '../domain/weekly_event.dart';
import 'community_messages.dart';
import 'widgets/post_grid.dart';

/// Localized text for weekly events.
extension EventMessages on AppLocalizations {
  /// Rounded down, so that nobody counts on time that is not there.
  String eventTimeLeft(Duration left) {
    if (left.inHours < 1) return eventLastHour;
    if (left.inDays < 1) return eventHoursLeft(left.inHours);
    return eventDaysLeft(left.inDays);
  }
}

/// The event of the week with its posts, a tab of the community. Open to
/// guests; the past events ask for an account.
class EventTab extends ConsumerStatefulWidget {
  const EventTab({super.key, this.bottomPadding = 24});

  final double bottomPadding;

  @override
  ConsumerState<EventTab> createState() => _EventTabState();
}

class _EventTabState extends ConsumerState<EventTab> {
  @override
  void initState() {
    super.initState();
    // The app may have been open since last week.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      if (ref.read(currentEventProvider).value?.isOver() ?? false) {
        ref.invalidate(currentEventProvider);
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final current = ref.watch(currentEventProvider);
    final pastEvents = ref.watch(isSignedInProvider)
        ? TextButton.icon(
            onPressed: () => context.push(AppRoutes.pastEvents),
            icon: const Icon(Icons.history_rounded, size: 20),
            label: Text(l10n.eventPast),
          )
        : null;

    if (current.value case final event?) {
      return PostGrid(
        key: ValueKey(event.event.week),
        list: PostList.event(event.event.week),
        header: _EventHeader(current: event, pastEvents: pastEvents),
        emptyTitle: l10n.eventEmpty,
        emptyMessage: l10n.eventEmptyMessage,
        bottomPadding: widget.bottomPadding,
        onRefresh: () => ref.invalidate(currentEventProvider),
      );
    }
    if (current.isLoading) {
      return Center(
        child: CircularProgressIndicator(semanticsLabel: l10n.communityLoading),
      );
    }
    if (current.error case final error?) {
      return PlaceholderView(
        icon: Icons.cloud_off_rounded,
        title: l10n.eventError,
        message: l10n.boardFailureMessage(boardFailureOf(error)),
        footer: FilledButton(
          onPressed: () => ref.invalidate(currentEventProvider),
          child: Text(l10n.retry),
        ),
      );
    }
    return PlaceholderView(
      icon: Icons.event_rounded,
      title: l10n.eventNone,
      message: l10n.eventNoneMessage,
      accentColor: AppColors.mustard,
      footer: pastEvents,
    );
  }
}

class _EventHeader extends StatelessWidget {
  const _EventHeader({required this.current, required this.pastEvents});

  final CurrentEvent current;
  final Widget? pastEvents;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final textTheme = Theme.of(context).textTheme;
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 14, 16, 0),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Container(
            padding: const EdgeInsets.all(16),
            decoration: const BoxDecoration(
              color: AppColors.mustard,
              borderRadius: AppRadius.mdAll,
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Wrap(
                  spacing: 8,
                  runSpacing: 6,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    Text(l10n.eventThemeLabel, style: textTheme.labelLarge),
                    PillLabel(
                      text: l10n.eventTimeLeft(current.timeLeft()),
                      icon: Icons.schedule_rounded,
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                Semantics(
                  header: true,
                  child: Text(
                    l10n.textOf(current.event.theme),
                    style: textTheme.titleLarge,
                  ),
                ),
                const SizedBox(height: 8),
                Text(l10n.eventHowTo, style: textTheme.bodyMedium),
              ],
            ),
          ),
          if (pastEvents case final pastEvents?)
            Align(alignment: AlignmentDirectional.centerEnd, child: pastEvents),
        ],
      ),
    );
  }
}

/// The events of earlier weeks that have posts.
class PastEventsScreen extends ConsumerWidget {
  const PastEventsScreen({super.key});

  Future<void> _loadMore(BuildContext context, WidgetRef ref) async {
    final messenger = ScaffoldMessenger.of(context);
    final message = AppLocalizations.of(context).eventPastError;
    if (!await ref.read(pastEventsProvider.notifier).loadMore()) {
      showCommunityMessage(messenger, message);
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final state = ref.watch(pastEventsProvider);

    final Widget body;
    if (state.value case final loaded?) {
      body = loaded.events.isEmpty
          ? PlaceholderView(
              icon: Icons.event_rounded,
              title: l10n.eventPastEmpty,
              message: l10n.eventPastEmptyMessage,
              accentColor: AppColors.mustard,
            )
          : ListView(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
              children: [
                for (final event in loaded.events)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 10),
                    child: _PastEventCard(event: event),
                  ),
                if (loaded.hasMore)
                  Center(
                    child: TextButton(
                      onPressed: loaded.loadingMore
                          ? null
                          : () => _loadMore(context, ref),
                      child: Text(l10n.eventPastMore),
                    ),
                  ),
              ],
            );
    } else if (state.error case final error? when !state.isLoading) {
      body = PlaceholderView(
        icon: Icons.cloud_off_rounded,
        title: l10n.eventPastError,
        message: l10n.boardFailureMessage(boardFailureOf(error)),
        footer: FilledButton(
          onPressed: () => ref.invalidate(pastEventsProvider),
          child: Text(l10n.retry),
        ),
      );
    } else {
      body = const Center(child: CircularProgressIndicator());
    }
    return TaskScaffold(title: l10n.eventPast, body: body);
  }
}

class _PastEventCard extends StatelessWidget {
  const _PastEventCard({required this.event});

  final WeeklyEvent event;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    return Semantics(
      container: true,
      button: true,
      child: Material(
        color: AppColors.surface,
        shape: const RoundedRectangleBorder(
          borderRadius: AppRadius.mdAll,
          side: BorderSide(color: AppColors.outline),
        ),
        clipBehavior: Clip.antiAlias,
        child: ListTile(
          contentPadding: const EdgeInsets.symmetric(horizontal: 16),
          title: Text(l10n.textOf(event.theme)),
          subtitle: Text(l10n.eventWeeksAgo(event.weeksAgo())),
          trailing: ExcludeSemantics(
            child: Icon(
              Directionality.of(context) == TextDirection.rtl
                  ? Icons.chevron_left_rounded
                  : Icons.chevron_right_rounded,
            ),
          ),
          onTap: () => Navigator.of(context, rootNavigator: true).push(
            MaterialPageRoute<void>(
              builder: (_) => EventPostsScreen(event: event),
            ),
          ),
        ),
      ),
    );
  }
}

/// The posts of a past event.
class EventPostsScreen extends StatelessWidget {
  const EventPostsScreen({super.key, required this.event});

  final WeeklyEvent event;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    return TaskScaffold(
      title: l10n.textOf(event.theme),
      onClose: () => Navigator.of(context).pop(),
      body: PostGrid(
        list: PostList.event(event.week),
        emptyTitle: l10n.eventEmpty,
        emptyMessage: l10n.eventEmptyMessage,
      ),
    );
  }
}
