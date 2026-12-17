import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../../../../l10n/app_localizations.dart';

/// "Resend code" button with a cooldown.
///
/// The cooldown starts when the widget appears (a code was just sent) and
/// restarts after every successful [onResend].
class ResendCodeButton extends StatefulWidget {
  const ResendCodeButton({
    super.key,
    required this.onResend,
    this.cooldown = const Duration(seconds: 60),
  });

  /// Sends a new code and handles its own errors. Returns true when a code
  /// was sent, which restarts the cooldown.
  final Future<bool> Function() onResend;
  final Duration cooldown;

  @override
  State<ResendCodeButton> createState() => _ResendCodeButtonState();
}

class _ResendCodeButtonState extends State<ResendCodeButton> {
  Timer? _timer;
  int _secondsLeft = 0;
  bool _sending = false;

  @override
  void initState() {
    super.initState();
    _secondsLeft = widget.cooldown.inSeconds;
    _tick();
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  void _startCooldown() {
    setState(() => _secondsLeft = widget.cooldown.inSeconds);
    _tick();
  }

  void _tick() {
    _timer?.cancel();
    _timer = Timer.periodic(const Duration(seconds: 1), (timer) {
      if (!mounted) return;
      setState(() => _secondsLeft--);
      if (_secondsLeft <= 0) timer.cancel();
    });
  }

  Future<void> _resend() async {
    setState(() => _sending = true);
    final sent = await widget.onResend();
    if (!mounted) return;
    setState(() => _sending = false);
    if (sent) _startCooldown();
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final waiting = _secondsLeft > 0;

    return Center(
      child: TextButton(
        onPressed: waiting || _sending ? null : _resend,
        child: _sending
            ? Semantics(
                label: l10n.resendCode,
                child: const SizedBox.square(
                  dimension: 20,
                  child: CircularProgressIndicator(strokeWidth: 2),
                ),
              )
            : Text(
                waiting ? l10n.resendCodeIn(_secondsLeft) : l10n.resendCode,
                textAlign: TextAlign.center,
              ),
      ),
    );
  }
}
