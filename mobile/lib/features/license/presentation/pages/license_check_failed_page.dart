import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../../app/pou_app_colors.dart';
import '../../../auth/presentation/bloc/auth_bloc.dart';
import '../../../auth/presentation/bloc/auth_event.dart';
import '../../../auth/presentation/widgets/delete_account_button.dart';
import '../../../auth/presentation/widgets/welcome_pou_brand.dart';
import '../bloc/license_bloc.dart';
import '../bloc/license_event.dart';
import '../bloc/license_state.dart';

/// Shown when the license check itself fails, before any payment result.
class LicenseCheckFailedPage extends StatelessWidget {
  const LicenseCheckFailedPage({super.key, required this.message});

  final String message;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      key: const Key('license_check_failed_screen'),
      backgroundColor: const Color(0xFFF4F7F2),
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(24, 28, 24, 16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Image(
                    image: AssetImage(WelcomePouBrand.logoAsset),
                    width: 28,
                    height: 28,
                  ),
                  SizedBox(width: 8),
                  Text(
                    'PouApp',
                    style: TextStyle(
                      color: pouInk,
                      fontSize: 24,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                ],
              ),
              const Spacer(),
              const Icon(Icons.wifi_off_rounded, size: 42, color: pouBrand),
              const SizedBox(height: 16),
              const Text(
                'Não foi possível\nverificar o acesso',
                textAlign: TextAlign.center,
                style: TextStyle(
                  color: pouInk,
                  fontSize: 28,
                  fontWeight: FontWeight.w800,
                  height: 1.1,
                ),
              ),
              const SizedBox(height: 12),
              Text(
                message,
                textAlign: TextAlign.center,
                style: const TextStyle(
                  color: Color(0xFF5F6B63),
                  fontSize: 16,
                  height: 1.35,
                ),
              ),
              const Spacer(),
              BlocBuilder<LicenseBloc, LicenseState>(
                builder: (context, state) {
                  final checking = state is LicenseChecking;
                  return SizedBox(
                    height: 52,
                    child: FilledButton(
                      key: const Key('license_check_failed_retry'),
                      onPressed: checking
                          ? null
                          : () {
                              context.read<LicenseBloc>().add(
                                const LicenseCheckRequested(forceRemote: true),
                              );
                            },
                      style: FilledButton.styleFrom(
                        backgroundColor: pouBrand,
                        foregroundColor: Colors.white,
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(14),
                        ),
                      ),
                      child: checking
                          ? const SizedBox(
                              width: 22,
                              height: 22,
                              child: CircularProgressIndicator(
                                strokeWidth: 2.2,
                                color: Colors.white,
                              ),
                            )
                          : const Text('Tentar novamente'),
                    ),
                  );
                },
              ),
              TextButton(
                onPressed: () {
                  context.read<LicenseBloc>().add(const LicenseCacheCleared());
                  context.read<AuthBloc>().add(const AuthLogoutRequested());
                },
                child: const Text('Sair da conta'),
              ),
              const DeleteAccountButton(),
            ],
          ),
        ),
      ),
    );
  }
}
