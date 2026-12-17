import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/router/app_routes.dart';
import '../../../core/theme/app_colors.dart';
import '../../../l10n/app_localizations.dart';
import '../../auth/presentation/widgets/form_error_banner.dart';
import '../../auth/presentation/widgets/loading_button.dart';
import '../application/boards_providers.dart';
import '../domain/board_code.dart';
import '../domain/board_failure.dart';
import 'board_messages.dart';
import 'widgets/board_code_field.dart';

/// Joins a board with its 6-character code.
class JoinBoardScreen extends ConsumerStatefulWidget {
  const JoinBoardScreen({super.key, this.initialCode = ''});

  /// Prefilled code, for example from an invitation link.
  final String initialCode;

  @override
  ConsumerState<JoinBoardScreen> createState() => _JoinBoardScreenState();
}

class _JoinBoardScreenState extends ConsumerState<JoinBoardScreen> {
  late final _controller = TextEditingController(
    text: normalizeBoardCode(widget.initialCode),
  );
  bool _loading = false;
  BoardFailure? _failure;

  @override
  void initState() {
    super.initState();
    _controller.addListener(_onCodeChanged);
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  String get _code => _controller.text;

  void _onCodeChanged() {
    // Rebuild for the button state; an edited code clears the old error.
    setState(() => _failure = null);
  }

  Future<void> _paste() async {
    final data = await Clipboard.getData(Clipboard.kTextPlain);
    final text = data?.text;
    if (text == null || !mounted) return;
    final code = normalizeBoardCode(text);
    _controller.value = TextEditingValue(
      text: code,
      selection: TextSelection.collapsed(offset: code.length),
    );
  }

  Future<void> _submit() async {
    if (!isCompleteBoardCode(_code) || _loading) return;
    FocusScope.of(context).unfocus();
    setState(() {
      _loading = true;
      _failure = null;
    });
    try {
      final board = await ref.read(boardsRepositoryProvider).joinByCode(_code);
      ref.invalidate(myBoardsProvider);
      if (!mounted) return;
      context.pushReplacement(AppRoutes.boardPath(board.id));
    } catch (error) {
      if (!mounted) return;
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

    return Scaffold(
      appBar: AppBar(
        // Also shown when the screen was opened directly (for example after
        // signing in from the account gate), where there is nothing to pop.
        leading: BackButton(
          onPressed: () =>
              context.canPop() ? context.pop() : context.go(AppRoutes.home),
        ),
        title: Text(l10n.joinScreenTitle),
      ),
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.fromLTRB(24, 16, 24, 24),
          children: [
            ExcludeSemantics(
              child: Center(
                child: Container(
                  width: 88,
                  height: 88,
                  decoration: const BoxDecoration(
                    color: AppColors.lavender,
                    shape: BoxShape.circle,
                  ),
                  child: const Icon(
                    Icons.tag_rounded,
                    size: 40,
                    color: AppColors.ink,
                  ),
                ),
              ),
            ),
            const SizedBox(height: 20),
            Semantics(
              header: true,
              child: Text(
                l10n.joinCodeHeading,
                style: textTheme.headlineSmall,
                textAlign: TextAlign.center,
              ),
            ),
            const SizedBox(height: 6),
            Text(
              l10n.joinCodeMessage,
              style: textTheme.bodyMedium?.copyWith(color: AppColors.mutedText),
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 28),
            BoardCodeField(
              controller: _controller,
              enabled: !_loading,
              onSubmitted: (_) => _submit(),
            ),
            Align(
              alignment: AlignmentDirectional.centerEnd,
              child: TextButton.icon(
                onPressed: _loading ? null : _paste,
                icon: const Icon(Icons.content_paste_rounded, size: 20),
                label: Text(l10n.joinCodePaste),
              ),
            ),
            const SizedBox(height: 12),
            if (_failure != null) ...[
              FormErrorBanner(message: l10n.boardFailureMessage(_failure!)),
              const SizedBox(height: 16),
            ],
            LoadingButton(
              label: l10n.joinCodeSubmit,
              loading: _loading,
              onPressed: isCompleteBoardCode(_code) ? _submit : null,
            ),
          ],
        ),
      ),
    );
  }
}
