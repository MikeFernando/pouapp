import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../domain/freight_request.dart';
import '../../domain/freight_route.dart';
import '../widgets/freight_destination_sheet.dart';

const _ink = Color(0xFF112E0E);
const _muted = Color(0xFF6E7C6A);
const _canvas = Color(0xFFF7F6F2);
const _pill = Color(0xFFD7F3D2);
const _pale = Color(0xFFE7F4E4);

/// Freight request for the Apiaí–Curitiba route.
class FreightPage extends StatefulWidget {
  const FreightPage({
    super.key,
    this.onBack,
    this.routes,
    this.mapTiles = true,
  });

  final VoidCallback? onBack;
  final FreightRouteLookup? routes;
  final bool mapTiles;

  @override
  State<FreightPage> createState() => _FreightPageState();
}

class _FreightPageState extends State<FreightPage> {
  final _stackKey = GlobalKey();
  final _directionKey = GlobalKey();
  var _direction = FreightDirection.toCuritiba;
  double? _collapsedTop;

  void _back() {
    final onBack = widget.onBack;
    if (onBack != null) {
      onBack();
      return;
    }
    Navigator.of(context).maybePop();
  }

  void _measureSheetAnchor() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      final stack = _stackKey.currentContext?.findRenderObject() as RenderBox?;
      final direction =
          _directionKey.currentContext?.findRenderObject() as RenderBox?;
      if (stack == null ||
          direction == null ||
          !stack.hasSize ||
          !direction.hasSize) {
        return;
      }
      final buttonsBottom = direction
          .localToGlobal(Offset(0, direction.size.height), ancestor: stack)
          .dy;
      final maxTop = stack.size.height - 168;
      final next = (buttonsBottom + 12).clamp(0.0, maxTop);
      if (_collapsedTop == next) return;
      setState(() => _collapsedTop = next);
    });
  }

  @override
  Widget build(BuildContext context) {
    _measureSheetAnchor();
    final page = AnnotatedRegion<SystemUiOverlayStyle>(
      value: SystemUiOverlayStyle.dark,
      child: ColoredBox(
        color: _canvas,
        child: SafeArea(
          bottom: false,
          child: Stack(
            key: _stackKey,
            children: [
              const Positioned(top: -14, right: 6, child: _HeaderSprig()),
              const Positioned(left: -18, bottom: 72, child: _FaintLeaf()),
              Column(
                children: [
                  _FreightHeader(onBack: _back),
                  Expanded(
                    child: LayoutBuilder(
                      builder: (context, constraints) {
                        final photoHeight = _photoHeight(
                          constraints.maxHeight,
                          constraints.maxWidth,
                        );
                        return ListView(
                          key: const Key('freight_scroll'),
                          padding: const EdgeInsets.fromLTRB(20, 14, 20, 220),
                          children: [
                            _RouteCard(photoHeight: photoHeight),
                            const SizedBox(height: 14),
                            _DirectionSelector(
                              key: _directionKey,
                              direction: _direction,
                              onChanged: (value) =>
                                  setState(() => _direction = value),
                            ),
                          ],
                        );
                      },
                    ),
                  ),
                ],
              ),
              if (_collapsedTop != null)
                FreightDestinationSheet(
                  collapsedTop: _collapsedTop!,
                  expandedTop: 0,
                  routes: widget.routes,
                  mapTiles: widget.mapTiles,
                ),
            ],
          ),
        ),
      ),
    );

    return Scaffold(
      backgroundColor: _canvas,
      resizeToAvoidBottomInset: true,
      body: page,
    );
  }
}

class _FreightHeader extends StatelessWidget {
  const _FreightHeader({required this.onBack});

  final VoidCallback onBack;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 4, 20, 8),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          Semantics(
            button: true,
            label: 'Voltar',
            child: DecoratedBox(
              decoration: const BoxDecoration(
                shape: BoxShape.circle,
                boxShadow: [
                  BoxShadow(
                    color: Color(0x1A000000),
                    blurRadius: 8,
                    offset: Offset(0, 2),
                  ),
                ],
              ),
              child: Material(
                color: Colors.white,
                shape: const CircleBorder(),
                child: InkWell(
                  key: const Key('freight_back'),
                  customBorder: const CircleBorder(),
                  onTap: onBack,
                  child: const SizedBox(
                    width: 44,
                    height: 44,
                    child: Icon(
                      Icons.arrow_back_ios_new_rounded,
                      size: 18,
                      color: _ink,
                    ),
                  ),
                ),
              ),
            ),
          ),
          const SizedBox(width: 10),
          const Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Fretes',
                  style: TextStyle(
                    color: _ink,
                    fontSize: 28,
                    height: 1,
                    fontWeight: FontWeight.w800,
                  ),
                ),
                SizedBox(height: 3),
                Text(
                  'Apiaí ⇄ Curitiba',
                  style: TextStyle(
                    color: _muted,
                    fontSize: 14.5,
                    height: 1.1,
                    fontWeight: FontWeight.w500,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _RouteCard extends StatelessWidget {
  const _RouteCard({required this.photoHeight});

  final double photoHeight;

  @override
  Widget build(BuildContext context) {
    return ClipRRect(
      borderRadius: BorderRadius.circular(26),
      child: DecoratedBox(
        decoration: const BoxDecoration(
          color: _ink,
          image: DecorationImage(
            image: AssetImage(
              'assets/images/pouapp-fretes-cartao-fundo-folhas.jpg',
            ),
            fit: BoxFit.cover,
            alignment: Alignment(-0.45, 0.7),
          ),
        ),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 16, 16, 16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const _RouteBadge(),
              const SizedBox(height: 12),
              const Text(
                'Leve ou traga sua\nencomenda',
                style: TextStyle(
                  color: Colors.white,
                  fontSize: 28,
                  height: 1.08,
                  fontWeight: FontWeight.w800,
                ),
              ),
              const SizedBox(height: 14),
              ClipRRect(
                borderRadius: BorderRadius.circular(20),
                child: SizedBox(
                  height: photoHeight,
                  width: double.infinity,
                  child: const Image(
                    image: AssetImage('assets/images/pouapp-montana-prata.jpg'),
                    fit: BoxFit.cover,
                    alignment: Alignment(0, 0.08),
                    filterQuality: FilterQuality.high,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _RouteBadge extends StatelessWidget {
  const _RouteBadge();

  @override
  Widget build(BuildContext context) {
    return DecoratedBox(
      decoration: BoxDecoration(
        color: _pill,
        borderRadius: BorderRadius.circular(20),
      ),
      child: const Padding(
        padding: EdgeInsets.fromLTRB(8, 5, 10, 5),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            DecoratedBox(
              decoration: BoxDecoration(
                color: Color(0xFF2E8A3C),
                shape: BoxShape.circle,
              ),
              child: SizedBox(width: 8, height: 8),
            ),
            SizedBox(width: 6),
            Text(
              'Rota ativa',
              style: TextStyle(
                color: _ink,
                fontSize: 13,
                fontWeight: FontWeight.w600,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _DirectionSelector extends StatelessWidget {
  const _DirectionSelector({
    super.key,
    required this.direction,
    required this.onChanged,
  });

  final FreightDirection direction;
  final ValueChanged<FreightDirection> onChanged;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: 50,
      child: Row(
        children: [
          Expanded(
            child: _DirectionOption(
              key: const Key('freight_direction_curitiba'),
              label: 'Levar para Curitiba',
              selected: direction == FreightDirection.toCuritiba,
              onTap: () => onChanged(FreightDirection.toCuritiba),
            ),
          ),
          const SizedBox(width: 8),
          Expanded(
            child: _DirectionOption(
              key: const Key('freight_direction_apiai'),
              label: 'Trazer para Apiaí',
              selected: direction == FreightDirection.toApiai,
              onTap: () => onChanged(FreightDirection.toApiai),
            ),
          ),
        ],
      ),
    );
  }
}

class _DirectionOption extends StatelessWidget {
  const _DirectionOption({
    super.key,
    required this.label,
    required this.selected,
    required this.onTap,
  });

  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      selected: selected,
      label: label,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 200),
        curve: Curves.easeOut,
        decoration: BoxDecoration(
          color: selected ? _ink : _pale,
          borderRadius: BorderRadius.circular(16),
        ),
        child: Material(
          color: Colors.transparent,
          child: InkWell(
            borderRadius: BorderRadius.circular(16),
            onTap: onTap,
            child: Center(
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 6),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Icon(
                      Icons.arrow_forward_rounded,
                      size: 16,
                      color: selected ? Colors.white : _ink,
                    ),
                    const SizedBox(width: 4),
                    Flexible(
                      child: FittedBox(
                        fit: BoxFit.scaleDown,
                        child: Text(
                          label,
                          maxLines: 1,
                          style: TextStyle(
                            color: selected ? Colors.white : _ink,
                            fontSize: 14,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _HeaderSprig extends StatelessWidget {
  const _HeaderSprig();

  @override
  Widget build(BuildContext context) {
    return const IgnorePointer(
      child: Image(
        image: AssetImage(
          'assets/images/pouapp-fretes-galho-botanico-transparente.png',
        ),
        width: 74,
        height: 80,
        fit: BoxFit.contain,
        filterQuality: FilterQuality.high,
        excludeFromSemantics: true,
      ),
    );
  }
}

class _FaintLeaf extends StatelessWidget {
  const _FaintLeaf();

  @override
  Widget build(BuildContext context) {
    return IgnorePointer(
      child: Opacity(
        opacity: 0.10,
        child: Image.asset(
          'assets/bg-bottom-navigation.png',
          width: 120,
          height: 90,
          fit: BoxFit.cover,
          alignment: Alignment.bottomLeft,
          excludeFromSemantics: true,
        ),
      ),
    );
  }
}

double _photoHeight(double viewportHeight, double viewportWidth) {
  final photoWidth = viewportWidth - 72;
  // Reference crop: the Montana stays fully visible, roof through wheels.
  final ideal = photoWidth / 1.72;
  if (viewportHeight < 520) return ideal.clamp(120, ideal);
  return ideal;
}
