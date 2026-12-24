import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../license/presentation/bloc/license_bloc.dart';
import '../../../license/presentation/bloc/license_event.dart';
import '../bloc/auth_bloc.dart';
import '../bloc/auth_event.dart';

/// Confirms and deletes the signed-in PouApp account.
class DeleteAccountButton extends StatelessWidget {
  const DeleteAccountButton({
    super.key,
    this.color = const Color(0xFFB42318),
    this.fontSize,
    this.fontWeight,
    this.minTapHeight,
  });

  final Color color;
  final double? fontSize;
  final FontWeight? fontWeight;
  final double? minTapHeight;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      label: 'Excluir conta',
      child: TextButton(
        key: const Key('delete_account'),
        onPressed: () => confirmDeleteAccount(context),
        style: TextButton.styleFrom(
          foregroundColor: color,
          visualDensity: VisualDensity.compact,
          minimumSize: minTapHeight == null ? null : Size(44, minTapHeight!),
          tapTargetSize: minTapHeight == null
              ? null
              : MaterialTapTargetSize.shrinkWrap,
        ),
        child: Text(
          'Excluir conta',
          style: fontSize == null && fontWeight == null
              ? null
              : TextStyle(
                  fontSize: fontSize,
                  fontWeight: fontWeight,
                  color: color,
                ),
        ),
      ),
    );
  }
}

Future<void> confirmDeleteAccount(BuildContext context) async {
  final confirmed = await showDialog<bool>(
    context: context,
    builder: (context) {
      return AlertDialog(
        title: const Text('Excluir conta?'),
        content: const Text(
          'A conta e os dados do negócio serão apagados. A assinatura da Apple não é cancelada por aqui: cancele em Ajustes, Assinaturas, se ainda estiver ativa.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: const Text('Cancelar'),
          ),
          TextButton(
            key: const Key('delete_account_confirm'),
            onPressed: () => Navigator.of(context).pop(true),
            child: const Text('Excluir conta'),
          ),
        ],
      );
    },
  );
  if (confirmed != true || !context.mounted) return;
  context.read<LicenseBloc>().add(const LicenseCacheCleared());
  context.read<AuthBloc>().add(const AuthDeleteAccountRequested());
}
