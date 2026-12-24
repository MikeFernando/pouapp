import 'package:flutter/material.dart';

import '../../../../app/pou_app_colors.dart';

/// Loans recorded for the hortifruti.
class LoansPage extends StatelessWidget {
  const LoansPage({super.key});

  @override
  Widget build(BuildContext context) {
    return const _MenuDestinationPage(
      title: 'Empréstimos',
      emptyLabel: 'Nenhum empréstimo cadastrado.',
    );
  }
}

class _MenuDestinationPage extends StatelessWidget {
  const _MenuDestinationPage({required this.title, required this.emptyLabel});

  final String title;
  final String emptyLabel;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.white,
      appBar: AppBar(
        backgroundColor: pouBrand,
        foregroundColor: Colors.white,
        title: Text(title),
      ),
      body: Center(
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 32),
          child: Text(
            emptyLabel,
            textAlign: TextAlign.center,
            style: const TextStyle(
              color: Color(0xFF6B7280),
              fontSize: 16,
              fontWeight: FontWeight.w500,
            ),
          ),
        ),
      ),
    );
  }
}
