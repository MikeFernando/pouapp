import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../../injection_container.dart';
import '../../../auth/presentation/bloc/auth_bloc.dart';
import '../../../auth/presentation/bloc/auth_state.dart';
import '../../data/apple_subscription.dart';
import '../bloc/license_bloc.dart';
import '../bloc/license_event.dart';

enum AppleSubscribeAppearance { standard, paywall }

/// Subscribe and restore through the App Store, then recheck the license.
class AppleSubscribeActions extends StatefulWidget {
  const AppleSubscribeActions({
    super.key,
    this.appearance = AppleSubscribeAppearance.standard,
  });

  final AppleSubscribeAppearance appearance;

  @override
  State<AppleSubscribeActions> createState() => _AppleSubscribeActionsState();
}

class _AppleSubscribeActionsState extends State<AppleSubscribeActions> {
  var _busy = false;

  Future<void> _run({required bool restore}) async {
    if (_busy) return;
    final userId = _userId(context);
    if (userId == null) return;
    if (!sl.isRegistered<AppleSubscription>()) {
      _show('A assinatura da Apple não está disponível agora.');
      return;
    }

    setState(() => _busy = true);
    final error = restore
        ? await sl<AppleSubscription>().restore(userId)
        : await sl<AppleSubscription>().subscribe(userId);
    if (!mounted) return;
    setState(() => _busy = false);
    if (error != null) {
      _show(error);
      return;
    }
    context.read<LicenseBloc>().add(
      const LicenseCheckRequested(forceRemote: true),
    );
  }

  void _show(String message) {
    ScaffoldMessenger.of(context)
        .showSnackBar(SnackBar(content: Text(message)));
  }

  @override
  Widget build(BuildContext context) {
    final paywall = widget.appearance == AppleSubscribeAppearance.paywall;
    final label = _busy
        ? const SizedBox(
            width: 22,
            height: 22,
            child: CircularProgressIndicator(
              strokeWidth: 2.4,
              color: Colors.white,
            ),
          )
        : FittedBox(
            fit: BoxFit.scaleDown,
            child: Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                if (paywall) ...[
                  const Icon(Icons.apple, size: 22, color: Colors.white),
                  const SizedBox(width: 8),
                ],
                Text(
                  'Assinar com a Apple',
                  style: TextStyle(
                    fontSize: paywall ? 17 : 15,
                    fontWeight: FontWeight.w700,
                    letterSpacing: paywall ? -0.2 : 0,
                    color: Colors.white,
                  ),
                ),
              ],
            ),
          );

    return Column(
      children: [
        if (paywall)
          Semantics(
            button: true,
            label: 'Assinar com a Apple',
            child: SizedBox(
              width: double.infinity,
              height: 60,
              child: DecoratedBox(
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(18),
                  gradient: const LinearGradient(
                    begin: Alignment.topCenter,
                    end: Alignment.bottomCenter,
                    colors: [Color(0xFF0B6B34), Color(0xFF064E27)],
                  ),
                  boxShadow: const [
                    BoxShadow(
                      color: Color(0x33064E27),
                      blurRadius: 14,
                      offset: Offset(0, 6),
                    ),
                  ],
                ),
                child: Material(
                  color: Colors.transparent,
                  child: InkWell(
                    key: const Key('license_subscribe'),
                    borderRadius: BorderRadius.circular(18),
                    onTap: _busy ? null : () => _run(restore: false),
                    child: Center(child: label),
                  ),
                ),
              ),
            ),
          )
        else
          SizedBox(
            width: double.infinity,
            height: 52,
            child: FilledButton(
              key: const Key('license_subscribe'),
              onPressed: _busy ? null : () => _run(restore: false),
              style: FilledButton.styleFrom(
                backgroundColor: const Color(0xFF080808),
                foregroundColor: Colors.white,
                disabledBackgroundColor: const Color(0xFF143024)
                    .withValues(alpha: 0.55),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(14),
                ),
              ),
              child: label,
            ),
          ),
        if (!paywall) const SizedBox(height: 8),
        Semantics(
          button: true,
          label: 'Restaurar compra',
          child: TextButton(
            key: const Key('license_restore'),
            onPressed: _busy ? null : () => _run(restore: true),
            style: TextButton.styleFrom(
              foregroundColor: paywall
                  ? const Color(0xFF073B22)
                  : null,
              minimumSize: paywall ? const Size(44, 44) : null,
              padding: paywall
                  ? const EdgeInsets.symmetric(horizontal: 12)
                  : null,
              visualDensity: paywall ? VisualDensity.compact : null,
              tapTargetSize: paywall
                  ? MaterialTapTargetSize.shrinkWrap
                  : null,
            ),
            child: Text(
              'Restaurar compra',
              style: paywall
                  ? const TextStyle(
                      fontSize: 15,
                      fontWeight: FontWeight.w600,
                      color: Color(0xFF073B22),
                    )
                  : null,
            ),
          ),
        ),
      ],
    );
  }
}

String? _userId(BuildContext context) {
  final state = context.read<AuthBloc>().state;
  return switch (state) {
    Authenticated(:final user) => user.id,
    AuthLogoutInProgress(:final user) => user.id,
    _ => null,
  };
}
