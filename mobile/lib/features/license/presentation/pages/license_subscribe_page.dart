import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../../injection_container.dart';
import '../../../auth/presentation/bloc/auth_bloc.dart';
import '../../../auth/presentation/bloc/auth_event.dart';
import '../../../auth/presentation/widgets/delete_account_button.dart';
import '../../data/apple_subscription.dart';
import '../bloc/license_bloc.dart';
import '../bloc/license_event.dart';
import '../widgets/apple_subscribe_actions.dart';
import '../widgets/legal_links.dart';

const _cream = Color(0xFFFAF7ED);
const _deep = Color(0xFF073B22);
const _action = Color(0xFF0B6B34);
const _muted = Color(0xFF4D6355);
const _mint = Color(0xFFEAF5EC);
const _mintLine = Color(0xFFD5E6D4);
const _iconWash = Color(0xFFE7F3EA);
const _orange = Color(0xFFF59E0B);
const _danger = Color(0xFFD92D20);
const _hairline = Color(0xFFE4E0D4);

const _headerAsset = 'assets/images/pouapp-hortifruti-cabecalho.jpg';
const _logoAsset = 'assets/images/pouapp-logo-texto-branco.png';

/// Paywall shown after signup, before the first Apple subscription.
class LicenseSubscribePage extends StatefulWidget {
  const LicenseSubscribePage({super.key});

  @override
  State<LicenseSubscribePage> createState() => _LicenseSubscribePageState();
}

class _LicenseSubscribePageState extends State<LicenseSubscribePage> {
  String? _price;

  @override
  void initState() {
    super.initState();
    _loadPrice();
  }

  Future<void> _loadPrice() async {
    if (!sl.isRegistered<AppleSubscription>()) return;
    final price = await sl<AppleSubscription>().offerPrice();
    if (!mounted || price == null) return;
    setState(() => _price = price);
  }

  @override
  Widget build(BuildContext context) {
    final topInset = MediaQuery.paddingOf(context).top;
    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: SystemUiOverlayStyle.light.copyWith(
        statusBarColor: Colors.transparent,
        statusBarIconBrightness: Brightness.light,
        statusBarBrightness: Brightness.dark,
        systemNavigationBarColor: _cream,
        systemNavigationBarIconBrightness: Brightness.dark,
      ),
      child: Scaffold(
        key: const Key('license_subscribe_screen'),
        backgroundColor: _cream,
        body: LayoutBuilder(
          builder: (context, constraints) {
            final reference = constraints.maxWidth <= 430;
            final photoHeight = reference ? 208.0 : 224.0;
            const overlap = 26.0;
            final cardTop = photoHeight - overlap;
            return Stack(
              children: [
                Positioned(
                  top: 0,
                  left: 0,
                  right: 0,
                  height: photoHeight,
                  child: const _HeroPhoto(),
                ),
                Positioned(
                  top: topInset + 8,
                  left: 23,
                  right: 22,
                  child: const _HeroBar(),
                ),
                Positioned(
                  top: cardTop,
                  left: 0,
                  right: 0,
                  bottom: 0,
                  child: _PaywallCard(price: _price),
                ),
              ],
            );
          },
        ),
      ),
    );
  }
}

class _HeroPhoto extends StatelessWidget {
  const _HeroPhoto();

  @override
  Widget build(BuildContext context) {
    return Image.asset(
      _headerAsset,
      fit: BoxFit.cover,
      alignment: const Alignment(0.08, -0.28),
      filterQuality: FilterQuality.high,
    );
  }
}

class _HeroBar extends StatelessWidget {
  const _HeroBar();

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: 40,
      child: Row(
        children: [
          Image.asset(
            _logoAsset,
            height: 38,
            width: 38 * 958 / 244,
            fit: BoxFit.contain,
            filterQuality: FilterQuality.high,
            semanticLabel: 'PouApp',
          ),
          const Spacer(),
          Container(
            height: 30,
            padding: const EdgeInsets.symmetric(horizontal: 14),
            alignment: Alignment.center,
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(999),
              border: Border.all(color: Colors.white, width: 1),
            ),
            child: const Text(
              'PLANO MENSAL',
              style: TextStyle(
                color: Colors.white,
                fontSize: 11.5,
                fontWeight: FontWeight.w600,
                letterSpacing: 0.7,
                height: 1,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _PaywallCard extends StatelessWidget {
  const _PaywallCard({required this.price});

  final String? price;

  @override
  Widget build(BuildContext context) {
    final bottomInset = MediaQuery.paddingOf(context).bottom;
    return DecoratedBox(
      decoration: const BoxDecoration(
        color: _cream,
        borderRadius: BorderRadius.vertical(top: Radius.circular(34)),
      ),
      child: LayoutBuilder(
        builder: (context, _) {
          return CustomScrollView(
            physics: const ClampingScrollPhysics(),
            slivers: [
              SliverPadding(
                padding: const EdgeInsets.fromLTRB(25, 20, 25, 0),
                sliver: SliverToBoxAdapter(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      const _CardHeader(),
                      const SizedBox(height: 16),
                      _PriceCard(price: price),
                      const SizedBox(height: 10),
                      const _Benefit(
                        icon: Icons.shopping_basket_outlined,
                        title: 'Catálogo e vendas do hortifruti',
                        detail: 'Produtos, preços e o caixa do dia.',
                      ),
                      const _Benefit(
                        icon: Icons.assignment_ind_outlined,
                        title: 'Clientes, notas e recebimentos',
                        detail: 'Quem comprou, o que ficou em aberto.',
                      ),
                      const _Benefit(
                        icon: Icons.verified_user_outlined,
                        title: 'Cobrança segura pela conta Apple',
                        detail: 'A assinatura renova todo mês.',
                        last: true,
                      ),
                      const SizedBox(height: 12),
                      const AppleSubscribeActions(
                        appearance: AppleSubscribeAppearance.paywall,
                      ),
                      const LegalLinks(
                        color: _muted,
                        fontSize: 14.5,
                        fontWeight: FontWeight.w500,
                        showDivider: true,
                        minTapHeight: 44,
                      ),
                      const DeleteAccountButton(
                        color: _danger,
                        fontSize: 15,
                        fontWeight: FontWeight.w600,
                        minTapHeight: 44,
                      ),
                    ],
                  ),
                ),
              ),
              SliverFillRemaining(
                hasScrollBody: false,
                child: Padding(
                  padding: EdgeInsets.fromLTRB(
                    25,
                    0,
                    25,
                    math.max(8, bottomInset),
                  ),
                  child: const Align(
                    alignment: Alignment.bottomCenter,
                    child: _Footer(),
                  ),
                ),
              ),
            ],
          );
        },
      ),
    );
  }
}

class _CardHeader extends StatelessWidget {
  const _CardHeader();

  @override
  Widget build(BuildContext context) {
    return const Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            SizedBox(
              width: 16,
              height: 2.5,
              child: DecoratedBox(
                decoration: BoxDecoration(
                  color: _orange,
                  borderRadius: BorderRadius.all(Radius.circular(99)),
                ),
              ),
            ),
            SizedBox(width: 8),
            Text(
              'HORTIFRUTI',
              style: TextStyle(
                color: _deep,
                fontSize: 12,
                fontWeight: FontWeight.w700,
                letterSpacing: 2,
                height: 1,
              ),
            ),
          ],
        ),
        SizedBox(height: 10),
        Text(
          'Assine o PouApp',
          maxLines: 1,
          softWrap: false,
          overflow: TextOverflow.visible,
          style: TextStyle(
            color: _deep,
            fontSize: 37,
            fontWeight: FontWeight.w800,
            height: 1.02,
            letterSpacing: -0.8,
          ),
        ),
        SizedBox(height: 10),
        Text(
          'Vendas, clientes e notas no mesmo lugar.\nA cobrança fica com a Apple.',
          style: TextStyle(
            color: _muted,
            fontSize: 16,
            fontWeight: FontWeight.w400,
            height: 21.5 / 16,
          ),
        ),
      ],
    );
  }
}

class _PriceCard extends StatelessWidget {
  const _PriceCard({required this.price});

  final String? price;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.fromLTRB(16, 15, 16, 14),
      decoration: BoxDecoration(
        color: _mint,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: _mintLine),
      ),
      child: Row(
        children: [
          Container(
            width: 43,
            height: 43,
            decoration: const BoxDecoration(
              color: Colors.white,
              shape: BoxShape.circle,
            ),
            child: const Icon(
              Icons.calendar_today_outlined,
              size: 20,
              color: _action,
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const FittedBox(
                  fit: BoxFit.scaleDown,
                  alignment: Alignment.centerLeft,
                  child: Text(
                    'Assinatura mensal',
                    maxLines: 1,
                    style: TextStyle(
                      color: _deep,
                      fontSize: 16,
                      fontWeight: FontWeight.w700,
                      height: 1.15,
                      letterSpacing: -0.2,
                    ),
                  ),
                ),
                const SizedBox(height: 2),
                const FittedBox(
                  fit: BoxFit.scaleDown,
                  alignment: Alignment.centerLeft,
                  child: Text(
                    'Renovação automática',
                    maxLines: 1,
                    style: TextStyle(
                      color: _muted,
                      fontSize: 13.5,
                      height: 1.2,
                    ),
                  ),
                ),
              ],
            ),
          ),
          if (price != null) ...[
            const SizedBox(width: 8),
            Flexible(
              child: Align(
                alignment: Alignment.centerRight,
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  alignment: Alignment.centerRight,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.end,
                    children: [
                      Text(
                        price!,
                        maxLines: 1,
                        style: const TextStyle(
                          color: _deep,
                          fontSize: 32,
                          fontWeight: FontWeight.w800,
                          height: 1,
                          letterSpacing: -0.6,
                        ),
                      ),
                      const SizedBox(height: 3),
                      const Text(
                        'por mês',
                        style: TextStyle(
                          color: _muted,
                          fontSize: 13,
                          height: 1,
                        ),
                      ),
                      const SizedBox(height: 2),
                      const CustomPaint(
                        size: Size(28, 6),
                        painter: _PriceUnderline(),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }
}

class _PriceUnderline extends CustomPainter {
  const _PriceUnderline();

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = _orange
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.6
      ..strokeCap = StrokeCap.round;
    final path = Path()
      ..moveTo(1, size.height * 0.35)
      ..quadraticBezierTo(
        size.width * 0.5,
        size.height * 1.15,
        size.width - 1,
        size.height * 0.25,
      );
    canvas.drawPath(path, paint);
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}

class _Benefit extends StatelessWidget {
  const _Benefit({
    required this.icon,
    required this.title,
    required this.detail,
    this.last = false,
  });

  final IconData icon;
  final String title;
  final String detail;
  final bool last;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 8),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          Container(
            width: 46,
            height: 46,
            decoration: const BoxDecoration(
              color: _iconWash,
              shape: BoxShape.circle,
            ),
            child: Icon(icon, size: 22, color: _action),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Container(
              padding: const EdgeInsets.only(bottom: 8),
              decoration: BoxDecoration(
                border: last
                    ? null
                    : const Border(bottom: BorderSide(color: _hairline)),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    title,
                    style: const TextStyle(
                      color: _deep,
                      fontSize: 15.5,
                      fontWeight: FontWeight.w700,
                      height: 1.15,
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    detail,
                    style: const TextStyle(
                      color: _muted,
                      fontSize: 13.5,
                      height: 1.2,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _Footer extends StatelessWidget {
  const _Footer();

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        const Expanded(
          child: Text(
            'Cancele quando quiser na Apple.',
            style: TextStyle(
              color: _muted,
              fontSize: 12.5,
              height: 1.2,
            ),
          ),
        ),
        Semantics(
          button: true,
          label: 'Sair da conta',
          child: TextButton(
            key: const Key('license_subscribe_logout'),
            onPressed: () {
              context.read<LicenseBloc>().add(const LicenseCacheCleared());
              context.read<AuthBloc>().add(const AuthLogoutRequested());
            },
            style: TextButton.styleFrom(
              foregroundColor: _deep,
              minimumSize: const Size(44, 44),
              padding: const EdgeInsets.symmetric(horizontal: 4),
              tapTargetSize: MaterialTapTargetSize.shrinkWrap,
            ),
            child: const Text(
              'Sair da conta',
              style: TextStyle(
                fontSize: 13.5,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
        ),
      ],
    );
  }
}
