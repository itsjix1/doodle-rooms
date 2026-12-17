import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../core/theme/app_colors.dart';
import '../../../../l10n/app_localizations.dart';
import '../../application/auth_providers.dart';
import '../../domain/auth_failure.dart';
import '../auth_messages.dart';

/// "Continue with Google" in Google's light theme: white fill, #747775
/// stroke, #1F1F1F medium text, the standard "G" logo and a pill shape, as
/// in Google's sign-in branding guidelines. The logo is the pre-approved
/// asset from Google, unmodified.
///
/// While [loading], the logo is replaced by a progress indicator and taps
/// are ignored. With a null [onPressed] it uses Google's disabled colours.
class GoogleSignInButton extends StatelessWidget {
  const GoogleSignInButton({
    super.key,
    required this.onPressed,
    this.loading = false,
  });

  final VoidCallback? onPressed;
  final bool loading;

  static const String logoAsset = 'assets/images/google_logo.png';

  static const Color _fill = Color(0xFFFFFFFF);
  static const Color _stroke = Color(0xFF747775);
  static const Color _text = Color(0xFF1F1F1F);
  static const Color _disabledText = Color(0x611F1F1F);
  static const Color _disabledStroke = Color(0x1F1F1F1F);

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final disabled = onPressed == null && !loading;

    return OutlinedButton(
      onPressed: loading ? null : onPressed,
      style: OutlinedButton.styleFrom(
        minimumSize: const Size.fromHeight(54),
        padding: const EdgeInsets.symmetric(horizontal: 12),
        shape: const StadiumBorder(),
        backgroundColor: _fill,
        foregroundColor: _text,
        disabledBackgroundColor: _fill,
        disabledForegroundColor: loading ? _text : _disabledText,
        side: BorderSide(color: disabled ? _disabledStroke : _stroke),
        // Roboto is the system font on Android; elsewhere the platform
        // falls back to its default sans-serif.
        textStyle: const TextStyle(
          fontFamily: 'Roboto',
          fontWeight: FontWeight.w500,
          fontSize: 14,
          height: 20 / 14,
        ),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          SizedBox.square(
            dimension: 20,
            child: loading
                ? const Padding(
                    padding: EdgeInsets.all(1),
                    child: CircularProgressIndicator(
                      strokeWidth: 2,
                      color: _text,
                    ),
                  )
                : Opacity(
                    opacity: disabled ? 0.38 : 1,
                    child: Image.asset(
                      logoAsset,
                      width: 20,
                      height: 20,
                      excludeFromSemantics: true,
                    ),
                  ),
          ),
          const SizedBox(width: 10),
          Flexible(
            child: Text(
              l10n.continueWithGoogle,
              overflow: TextOverflow.ellipsis,
            ),
          ),
        ],
      ),
    );
  }
}

/// [GoogleSignInButton] that runs the Google sign-in.
///
/// On success the router takes over (to onboarding for a new account).
/// Cancelling the account picker is silent. Failures go to [onFailure], or
/// to a snack bar when it is null.
class ContinueWithGoogleButton extends ConsumerStatefulWidget {
  const ContinueWithGoogleButton({
    super.key,
    this.enabled = true,
    this.onStart,
    this.onBusyChanged,
    this.onFailure,
  });

  /// False while another action of the screen is running.
  final bool enabled;

  /// Called when the user taps, e.g. to clear an earlier error.
  final VoidCallback? onStart;

  /// Called with true when the sign-in starts and false when it ends.
  final ValueChanged<bool>? onBusyChanged;

  final ValueChanged<AuthFailure>? onFailure;

  @override
  ConsumerState<ContinueWithGoogleButton> createState() =>
      _ContinueWithGoogleButtonState();
}

class _ContinueWithGoogleButtonState
    extends ConsumerState<ContinueWithGoogleButton> {
  bool _loading = false;

  void _setLoading(bool loading) {
    if (!mounted) return;
    setState(() => _loading = loading);
    widget.onBusyChanged?.call(loading);
  }

  Future<void> _signIn() async {
    FocusScope.of(context).unfocus();
    widget.onStart?.call();
    _setLoading(true);
    try {
      await ref.read(authRepositoryProvider).signInWithGoogle();
    } catch (error) {
      if (!mounted) return;
      final failure = failureOf(error);
      final onFailure = widget.onFailure;
      if (onFailure != null) {
        onFailure(failure);
      } else {
        ScaffoldMessenger.of(context)
          ..hideCurrentSnackBar()
          ..showSnackBar(
            SnackBar(
              content: Text(
                AppLocalizations.of(context).authFailureMessage(failure),
              ),
            ),
          );
      }
    } finally {
      _setLoading(false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return GoogleSignInButton(
      loading: _loading,
      onPressed: widget.enabled ? _signIn : null,
    );
  }
}

/// A thin rule with "or" in the middle, between sign-in options.
class OrDivider extends StatelessWidget {
  const OrDivider({super.key});

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;
    return Row(
      children: [
        const Expanded(child: Divider()),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16),
          child: Text(
            AppLocalizations.of(context).orDivider,
            style: textTheme.bodyMedium?.copyWith(color: AppColors.mutedText),
          ),
        ),
        const Expanded(child: Divider()),
      ],
    );
  }
}
