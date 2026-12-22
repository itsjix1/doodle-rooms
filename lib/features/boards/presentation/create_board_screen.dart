import 'dart:math';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/router/app_routes.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_radius.dart';
import '../../../core/widgets/task_scaffold.dart';
import '../../../l10n/app_localizations.dart';
import '../../auth/presentation/widgets/form_error_banner.dart';
import '../../auth/presentation/widgets/loading_button.dart';
import '../../challenge/domain/challenge.dart';
import '../../challenge/presentation/challenge_widgets.dart';
import '../../ideas/application/daily_idea_providers.dart';
import '../../ideas/domain/daily_idea.dart';
import '../../ideas/presentation/idea_widgets.dart';
import '../application/boards_providers.dart';
import '../domain/board.dart';
import '../domain/board_failure.dart';
import 'board_messages.dart';

/// Number of suggested titles in `boardTitleIdea`.
const int _titleIdeaCount = 10;

/// Board title as the server stores it: trimmed, whitespace runs collapsed.
String normalizeBoardTitle(String title) =>
    title.trim().replaceAll(RegExp(r'\s+'), ' ');

/// Form for a new board: type, title, player count and visibility, and for a
/// challenge how its first round is played. A board with the idea of the day is
/// always a free one.
class CreateBoardScreen extends ConsumerStatefulWidget {
  const CreateBoardScreen({
    super.key,
    this.initialVisibility = BoardVisibility.private,
    this.withIdea = false,
    this.random,
  });

  final BoardVisibility initialVisibility;

  /// Opens the board with the idea of the day, if there is one.
  final bool withIdea;

  /// Picks the suggested titles; replaced in tests.
  final Random? random;

  @override
  ConsumerState<CreateBoardScreen> createState() => _CreateBoardScreenState();
}

class _CreateBoardScreenState extends ConsumerState<CreateBoardScreen> {
  final _formKey = GlobalKey<FormState>();
  final _titleController = TextEditingController();
  late final Random _random = widget.random ?? Random();
  late BoardVisibility _visibility = widget.initialVisibility;

  /// The idea stays the one the user chose, also after midnight.
  late final DailyIdea? _idea = widget.withIdea
      ? ref.read(dailyIdeaProvider).value
      : null;

  BoardType _type = BoardType.free;
  int _maxPlayers = kBoardMaxPlayers;
  ChallengeOptions _challenge = const ChallengeOptions();
  int _titleIdea = -1;
  bool _loading = false;
  BoardFailure? _failure;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_titleIdea >= 0) return;
    _suggestTitle();
    if (_idea case final idea?) {
      _titleController.text = idea.boardTitle(
        AppLocalizations.of(context).localeName,
      );
    }
  }

  @override
  void dispose() {
    _titleController.dispose();
    super.dispose();
  }

  void _suggestTitle() {
    var next = _random.nextInt(_titleIdeaCount);
    if (next == _titleIdea) next = (next + 1) % _titleIdeaCount;
    _titleIdea = next;
    _titleController.text = AppLocalizations.of(context)
        .boardTitleIdea('$next');
  }

  String? _validateTitle(String? value) {
    final l10n = AppLocalizations.of(context);
    final title = normalizeBoardTitle(value ?? '');
    if (title.isEmpty) return l10n.errorBoardTitleEmpty;
    // Code points, like char_length() in the database.
    if (title.runes.length > kBoardTitleMaxLength) {
      return l10n.errorBoardTitleTooLong(kBoardTitleMaxLength);
    }
    return null;
  }

  Future<void> _submit() async {
    setState(() => _failure = null);
    if (!_formKey.currentState!.validate()) return;
    setState(() => _loading = true);
    try {
      final title = normalizeBoardTitle(_titleController.text);
      final board = switch (_idea) {
        final idea? =>
          await ref
              .read(dailyIdeaRepositoryProvider)
              .createBoard(
                idea: idea,
                title: title,
                maxPlayers: _maxPlayers,
                visibility: _visibility,
              ),
        null =>
          await ref
              .read(boardsRepositoryProvider)
              .createBoard(
                type: _type,
                title: title,
                maxPlayers: _maxPlayers,
                visibility: _type.isAlwaysPrivate
                    ? BoardVisibility.private
                    : _visibility,
                challenge: _type == BoardType.challenge ? _challenge : null,
              ),
      };
      ref.invalidate(myBoardsProvider);
      if (!mounted) return;
      // The room takes this screen's place: back from it returns to where
      // creating started.
      context.pushReplacement(AppRoutes.boardPath(board.id));
    } catch (error) {
      if (!mounted) return;
      if (boardFailureOf(error) == BoardFailure.ideaNotAvailable) {
        ref.invalidate(dailyIdeaProvider);
      }
      setState(() {
        _loading = false;
        _failure = boardFailureOf(error);
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final textTheme = Theme.of(context).textTheme;

    return TaskScaffold(
      closeIcon: true,
      title: l10n.createScreenTitle,
      bottomAction: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (_failure != null) ...[
            FormErrorBanner(message: l10n.boardFailureMessage(_failure!)),
            const SizedBox(height: 12),
          ],
          LoadingButton(
            label: l10n.createBoardSubmit,
            loading: _loading,
            onPressed: _submit,
          ),
        ],
      ),
      body: Form(
        key: _formKey,
        // Not a lazy ListView: every field must exist for the form to
        // validate it.
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(20, 4, 20, 24),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                _idea == null
                    ? l10n.createBoardSubtitle
                    : l10n.createIdeaSubtitle,
                style: textTheme.bodyMedium?.copyWith(
                  color: AppColors.mutedText,
                ),
              ),
              const SizedBox(height: 20),
              if (_idea case final idea?) ...[
                _SectionLabel(l10n.dailyIdeaTitle),
                Container(
                  padding: const EdgeInsets.all(16),
                  decoration: BoxDecoration(
                    color: AppColors.surface,
                    borderRadius: AppRadius.mdAll,
                    border: Border.all(color: AppColors.outline),
                  ),
                  child: IdeaText(idea: idea),
                ),
                const SizedBox(height: 10),
              ] else ...[
                _SectionLabel(l10n.boardTypeLabel),
                for (final type in BoardType.values) ...[
                  _BoardTypeCard(
                    type: type,
                    selected: type == _type,
                    onSelected: _loading
                        ? null
                        : () => setState(() => _type = type),
                  ),
                  const SizedBox(height: 10),
                ],
              ],
              if (_type == BoardType.challenge) ...[
                const SizedBox(height: 14),
                ChallengeOptionsPicker(
                  options: _challenge,
                  onChanged: _loading
                      ? null
                      : (options) => setState(() => _challenge = options),
                ),
                const SizedBox(height: 10),
              ],
              const SizedBox(height: 14),
              _SectionLabel(l10n.boardTitleLabel),
              TextFormField(
                controller: _titleController,
                enabled: !_loading,
                maxLength: kBoardTitleMaxLength,
                textInputAction: TextInputAction.done,
                textCapitalization: TextCapitalization.sentences,
                validator: _validateTitle,
                decoration: InputDecoration(
                  hintText: l10n.boardTitleLabel,
                  suffixIcon: IconButton(
                    tooltip: l10n.boardTitleShuffle,
                    icon: const Icon(Icons.casino_outlined),
                    onPressed: _loading ? null : () => setState(_suggestTitle),
                  ),
                ),
              ),
              const SizedBox(height: 14),
              _SectionLabel(l10n.playersLabel),
              Row(
                children: [
                  for (
                    var count = kBoardMinPlayers;
                    count <= kBoardMaxPlayers;
                    count++
                  ) ...[
                    if (count > kBoardMinPlayers) const SizedBox(width: 10),
                    Expanded(
                      child: _ChoicePill(
                        label: '$count',
                        semanticLabel: l10n.playersCount(count),
                        selected: count == _maxPlayers,
                        onTap: _loading
                            ? null
                            : () => setState(() => _maxPlayers = count),
                      ),
                    ),
                  ],
                ],
              ),
              const SizedBox(height: 24),
              _SectionLabel(l10n.visibilityLabel),
              if (!_type.isAlwaysPrivate) ...[
                SizedBox(
                  width: double.infinity,
                  child: SegmentedButton<BoardVisibility>(
                    showSelectedIcon: false,
                    segments: [
                      ButtonSegment(
                        value: BoardVisibility.private,
                        icon: const Icon(Icons.lock_outline_rounded),
                        label: Text(l10n.visibilityPrivate),
                      ),
                      ButtonSegment(
                        value: BoardVisibility.public,
                        icon: const Icon(Icons.public_rounded),
                        label: Text(l10n.visibilityPublic),
                      ),
                    ],
                    selected: {_visibility},
                    onSelectionChanged: _loading
                        ? null
                        : (selection) =>
                              setState(() => _visibility = selection.first),
                  ),
                ),
                const SizedBox(height: 8),
              ],
              Text(
                _type.isAlwaysPrivate
                    ? l10n.visibilityScrapbookNote
                    : _visibility == BoardVisibility.private
                    ? l10n.visibilityPrivateHint
                    : l10n.visibilityPublicHint,
                style: textTheme.bodySmall?.copyWith(
                  color: AppColors.mutedText,
                ),
              ),
              const SizedBox(height: 20),
              const _BoardInfoNote(),
            ],
          ),
        ),
      ),
    );
  }
}

class _SectionLabel extends StatelessWidget {
  const _SectionLabel(this.text);

  final String text;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Semantics(
        header: true,
        child: Text(text, style: Theme.of(context).textTheme.titleMedium),
      ),
    );
  }
}

/// Selectable card for a board type.
class _BoardTypeCard extends StatelessWidget {
  const _BoardTypeCard({
    required this.type,
    required this.selected,
    required this.onSelected,
  });

  final BoardType type;
  final bool selected;
  final VoidCallback? onSelected;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final textTheme = Theme.of(context).textTheme;

    final card = Material(
      color: selected ? AppColors.pink : AppColors.surface,
      shape: RoundedRectangleBorder(
        borderRadius: AppRadius.mdAll,
        side: BorderSide(
          color: selected ? AppColors.ink : AppColors.outline,
          width: selected ? 2 : 1.5,
        ),
      ),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onSelected,
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: Row(
            children: [
              Container(
                width: 48,
                height: 48,
                decoration: BoxDecoration(
                  color: selected ? AppColors.white : AppColors.background,
                  shape: BoxShape.circle,
                ),
                child: Icon(boardTypeIcon(type), color: AppColors.ink),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      l10n.boardTypeName(type),
                      style: textTheme.titleMedium,
                    ),
                    const SizedBox(height: 2),
                    Text(
                      l10n.boardTypeDescription(type),
                      style: textTheme.bodySmall?.copyWith(
                        color: selected ? AppColors.ink : AppColors.mutedText,
                      ),
                    ),
                  ],
                ),
              ),
              if (selected) ...[
                const SizedBox(width: 8),
                const Icon(Icons.check_circle_rounded, color: AppColors.ink),
              ],
            ],
          ),
        ),
      ),
    );

    return Semantics(
      container: true,
      button: true,
      inMutuallyExclusiveGroup: true,
      selected: selected,
      enabled: onSelected != null,
      child: card,
    );
  }
}

/// Pill-shaped single choice, e.g. a player count.
class _ChoicePill extends StatelessWidget {
  const _ChoicePill({
    required this.label,
    required this.semanticLabel,
    required this.selected,
    required this.onTap,
  });

  final String label;
  final String semanticLabel;
  final bool selected;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      container: true,
      button: true,
      inMutuallyExclusiveGroup: true,
      selected: selected,
      enabled: onTap != null,
      label: semanticLabel,
      excludeSemantics: true,
      child: Material(
        color: selected ? AppColors.ink : AppColors.surface,
        shape: StadiumBorder(
          side: BorderSide(
            color: selected ? AppColors.ink : AppColors.outline,
            width: 1.5,
          ),
        ),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          child: SizedBox(
            height: 52,
            child: Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Icon(
                  Icons.person_rounded,
                  size: 20,
                  color: selected ? AppColors.white : AppColors.ink,
                ),
                const SizedBox(width: 4),
                Text(
                  label,
                  style: Theme.of(context).textTheme.titleMedium?.copyWith(
                    color: selected ? AppColors.white : AppColors.ink,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Voice chat and inactivity rules, shown before creating a board.
class _BoardInfoNote extends StatelessWidget {
  const _BoardInfoNote();

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final style = Theme.of(context).textTheme.bodySmall;

    Widget line(IconData icon, String text) => Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        ExcludeSemantics(child: Icon(icon, size: 20, color: AppColors.ink)),
        const SizedBox(width: 10),
        Expanded(child: Text(text, style: style)),
      ],
    );

    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: AppColors.lavender.withValues(alpha: 0.35),
        borderRadius: AppRadius.mdAll,
      ),
      child: Column(
        children: [
          line(Icons.mic_none_rounded, l10n.boardInfoVoice),
          const SizedBox(height: 10),
          line(
            Icons.schedule_rounded,
            l10n.boardInfoExpiry(kBoardInactivityDays),
          ),
        ],
      ),
    );
  }
}
