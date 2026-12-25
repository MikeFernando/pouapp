import 'dart:async';

import 'package:flutter/material.dart';

import '../../data/freight_route_service.dart';
import '../../domain/freight_route.dart';
import '../pages/freight_navigation_page.dart';

const _ink = Color(0xFF112E0E);
const _muted = Color(0xFF6E7C6A);
const _line = Color(0xFFE4E7E1);
const _field = Color(0xFFF3F4F1);
const _chip = Color(0xFFF1F2EF);
const _brand = Color(0xFF24623A);

/// Destination sheet shown under the freight direction buttons.
class FreightDestinationSheet extends StatefulWidget {
  const FreightDestinationSheet({
    super.key,
    required this.collapsedTop,
    required this.expandedTop,
    this.routes,
    this.mapTiles = true,
  });

  final double collapsedTop;
  final double expandedTop;
  final FreightRouteLookup? routes;
  final bool mapTiles;

  @override
  State<FreightDestinationSheet> createState() =>
      _FreightDestinationSheetState();
}

class _FreightDestinationSheetState extends State<FreightDestinationSheet> {
  final _search = TextEditingController();
  final _focus = FocusNode();
  var _expanded = false;
  var _searching = false;
  var _dragging = false;
  var _opening = false;
  double? _dragTop;

  FreightRouteLookup get _routes => widget.routes ?? FreightRouteService();

  Future<void> _openAddress(String query) async {
    final text = query.trim();
    if (text.isEmpty || _opening) return;
    setState(() => _opening = true);
    try {
      final route = await _routes.resolve(text);
      if (!mounted) return;
      _focus.unfocus();
      setState(() => _opening = false);
      await Navigator.of(context).push(
        MaterialPageRoute<void>(
          builder: (_) => FreightNavigationPage(
            route: route,
            loadTiles: widget.mapTiles,
            routes: widget.routes,
          ),
        ),
      );
    } on FreightRouteException catch (error) {
      if (!mounted) return;
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text(error.message)));
    } catch (_) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Não foi possível abrir a rota.')),
      );
    } finally {
      if (mounted) setState(() => _opening = false);
    }
  }

  @override
  void dispose() {
    _search.dispose();
    _focus.dispose();
    super.dispose();
  }

  double get _restTop => _expanded ? widget.expandedTop : widget.collapsedTop;

  double get _top => _dragging ? (_dragTop ?? _restTop) : _restTop;

  void _expand({bool focusSearch = false}) {
    setState(() {
      _expanded = true;
      _dragging = false;
      _dragTop = null;
      if (focusSearch) _searching = true;
    });
    if (!focusSearch) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _focus.requestFocus();
    });
  }

  void _collapse() {
    _focus.unfocus();
    setState(() {
      _expanded = false;
      _searching = false;
      _dragging = false;
      _dragTop = null;
    });
  }

  void _onDragStart(DragStartDetails details) {
    setState(() {
      _dragging = true;
      _dragTop = _restTop;
    });
  }

  void _onDragUpdate(DragUpdateDetails details) {
    final current = _dragTop ?? _restTop;
    setState(() {
      _dragTop = (current + details.delta.dy).clamp(
        widget.expandedTop,
        widget.collapsedTop,
      );
    });
  }

  void _onDragEnd(DragEndDetails details) {
    final top = _dragTop ?? _restTop;
    final velocity = details.primaryVelocity ?? 0;
    final midpoint = (widget.expandedTop + widget.collapsedTop) / 2;
    final expand = velocity < -350 || (velocity <= 350 && top < midpoint);
    if (expand) {
      _expand(focusSearch: _searching);
    } else {
      _collapse();
    }
  }

  @override
  Widget build(BuildContext context) {
    return Stack(
      children: [
        AnimatedPositioned(
          key: const Key('freight_destination_sheet'),
          duration: _dragging
              ? Duration.zero
              : const Duration(milliseconds: 280),
          curve: Curves.easeOutCubic,
          top: _top,
          left: 0,
          right: 0,
          bottom: 0,
          child: Material(
            color: Colors.white,
            elevation: 10,
            shadowColor: const Color(0x33000000),
            borderRadius: const BorderRadius.vertical(top: Radius.circular(28)),
            clipBehavior: Clip.antiAlias,
            child: Column(
              children: [
                if (_opening) const LinearProgressIndicator(minHeight: 2),
                GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onVerticalDragStart: _onDragStart,
                  onVerticalDragUpdate: _onDragUpdate,
                  onVerticalDragEnd: _onDragEnd,
                  child: SizedBox(
                    width: double.infinity,
                    height: 28,
                    child: Center(
                      child: Container(
                        key: const Key('freight_destination_handle'),
                        width: 42,
                        height: 5,
                        decoration: BoxDecoration(
                          color: const Color(0xFFD5D8D2),
                          borderRadius: BorderRadius.circular(4),
                        ),
                      ),
                    ),
                  ),
                ),
                Expanded(
                  child: GestureDetector(
                    onVerticalDragStart: _expanded ? null : _onDragStart,
                    onVerticalDragUpdate: _expanded ? null : _onDragUpdate,
                    onVerticalDragEnd: _expanded ? null : _onDragEnd,
                    child: _searching
                        ? _ExpandedSearch(
                            controller: _search,
                            focusNode: _focus,
                            routes: _routes,
                            onBack: _collapse,
                            onSearchTap: () => _expand(focusSearch: true),
                            onPlace: _openAddress,
                          )
                        : _CollapsedSearch(
                            expanded: _expanded,
                            controller: _search,
                            focusNode: _focus,
                            onSearchTap: () => _expand(focusSearch: true),
                            onPlace: _openAddress,
                          ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }
}

class _CollapsedSearch extends StatelessWidget {
  const _CollapsedSearch({
    required this.expanded,
    required this.controller,
    required this.focusNode,
    required this.onSearchTap,
    required this.onPlace,
  });

  final bool expanded;
  final TextEditingController controller;
  final FocusNode focusNode;
  final VoidCallback onSearchTap;
  final ValueChanged<String> onPlace;

  @override
  Widget build(BuildContext context) {
    final bottom = MediaQuery.viewPaddingOf(context).bottom;
    return ListView(
      key: const Key('freight_destination_list'),
      physics: expanded
          ? const BouncingScrollPhysics()
          : const NeverScrollableScrollPhysics(),
      padding: EdgeInsets.fromLTRB(16, 0, 16, 24 + bottom),
      children: [
        _SearchField(
          controller: controller,
          focusNode: focusNode,
          readOnly: !expanded,
          onTap: onSearchTap,
          onSubmit: onPlace,
        ),
        const SizedBox(height: 16),
        _PlaceChips(onPlace: onPlace),
        const SizedBox(height: 22),
        const Text(
          'Recentes',
          style: TextStyle(
            color: _muted,
            fontSize: 15,
            fontWeight: FontWeight.w500,
          ),
        ),
        const SizedBox(height: 8),
        _RecentTile(
          title: 'Tunas do Paraná',
          subtitle: 'Tunas do Paraná, PR',
          onTap: () => onPlace('Tunas do Paraná, PR'),
        ),
        const Divider(height: 1, color: _line),
        _RecentTile(
          title: '970 Rua José',
          onTap: () => onPlace('970 Rua José'),
        ),
      ],
    );
  }
}

class _ExpandedSearch extends StatefulWidget {
  const _ExpandedSearch({
    required this.controller,
    required this.focusNode,
    required this.routes,
    required this.onBack,
    required this.onSearchTap,
    required this.onPlace,
  });

  final TextEditingController controller;
  final FocusNode focusNode;
  final FreightRouteLookup routes;
  final VoidCallback onBack;
  final VoidCallback onSearchTap;
  final ValueChanged<String> onPlace;

  @override
  State<_ExpandedSearch> createState() => _ExpandedSearchState();
}

class _ExpandedSearchState extends State<_ExpandedSearch> {
  Timer? _debounce;
  var _suggestions = const <FreightPlace>[];

  @override
  void initState() {
    super.initState();
    widget.controller.addListener(_onQueryChanged);
  }

  @override
  void dispose() {
    _debounce?.cancel();
    widget.controller.removeListener(_onQueryChanged);
    super.dispose();
  }

  void _onQueryChanged() {
    _debounce?.cancel();
    final query = widget.controller.text;
    _debounce = Timer(const Duration(milliseconds: 350), () async {
      if (query.trim().length < 3) {
        if (mounted) setState(() => _suggestions = const []);
        return;
      }
      try {
        final places = await widget.routes.search(query);
        if (!mounted || widget.controller.text != query) return;
        setState(() => _suggestions = places);
      } catch (_) {
        if (mounted) setState(() => _suggestions = const []);
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(12, 0, 16, 12),
          child: Row(
            children: [
              IconButton(
                key: const Key('freight_destination_back'),
                onPressed: widget.onBack,
                icon: const Icon(Icons.arrow_back_ios_new_rounded, size: 18),
                color: _ink,
              ),
              Expanded(
                child: _SearchField(
                  controller: widget.controller,
                  focusNode: widget.focusNode,
                  readOnly: false,
                  autofocus: true,
                  onTap: widget.onSearchTap,
                  onSubmit: widget.onPlace,
                ),
              ),
            ],
          ),
        ),
        Expanded(
          child: ListView(
            padding: EdgeInsets.fromLTRB(
              16,
              0,
              16,
              24 + MediaQuery.viewPaddingOf(context).bottom,
            ),
            children: [
              if (_suggestions.isNotEmpty) ...[
                for (final place in _suggestions) ...[
                  _RecentTile(
                    title: place.label,
                    onTap: () => widget.onPlace(place.query),
                  ),
                  const Divider(height: 1, color: _line),
                ],
                const SizedBox(height: 12),
              ],
              const _CategoryRow(),
              const SizedBox(height: 8),
              _SavedPlaceRow(
                icon: const _CasaIcon(size: 26),
                title: 'Casa',
                onTap: () => widget.onPlace('Casa'),
              ),
              const Divider(height: 1, color: _line),
              _SavedPlaceRow(
                icon: const _CeasaIcon(size: 26),
                title: 'Ceasa',
                onTap: () => widget.onPlace('Ceasa'),
              ),
              const SizedBox(height: 18),
              const Text(
                'Recentes',
                style: TextStyle(
                  color: _muted,
                  fontSize: 15,
                  fontWeight: FontWeight.w500,
                ),
              ),
              const SizedBox(height: 8),
              _RecentTile(
                title: 'Tunas do Paraná',
                subtitle: 'Tunas do Paraná, PR',
                onTap: () => widget.onPlace('Tunas do Paraná, PR'),
              ),
              const Divider(height: 1, color: _line),
              _RecentTile(
                title: '970 Rua José',
                onTap: () => widget.onPlace('970 Rua José'),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

class _SearchField extends StatelessWidget {
  const _SearchField({
    required this.controller,
    required this.focusNode,
    required this.readOnly,
    required this.onTap,
    required this.onSubmit,
    this.autofocus = false,
  });

  final TextEditingController controller;
  final FocusNode focusNode;
  final bool readOnly;
  final bool autofocus;
  final VoidCallback onTap;
  final ValueChanged<String> onSubmit;

  @override
  Widget build(BuildContext context) {
    return TextField(
      key: const Key('freight_destination_search'),
      controller: controller,
      focusNode: focusNode,
      readOnly: readOnly,
      autofocus: autofocus,
      onTap: onTap,
      onSubmitted: onSubmit,
      textInputAction: TextInputAction.search,
      style: const TextStyle(color: _ink, fontSize: 17),
      decoration: InputDecoration(
        hintText: 'Para onde?',
        hintStyle: const TextStyle(color: Color(0xFF8E958C), fontSize: 17),
        prefixIcon: const Icon(Icons.search_rounded, color: Color(0xFF8E958C)),
        suffixIcon: Padding(
          padding: const EdgeInsets.only(right: 6),
          child: DecoratedBox(
            decoration: const BoxDecoration(
              color: Color(0xFFE7EAE4),
              shape: BoxShape.circle,
            ),
            child: const Icon(Icons.mic_rounded, color: _ink, size: 20),
          ),
        ),
        suffixIconConstraints: const BoxConstraints(
          minWidth: 48,
          minHeight: 40,
        ),
        filled: true,
        fillColor: _field,
        contentPadding: const EdgeInsets.symmetric(vertical: 14),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(28),
          borderSide: BorderSide.none,
        ),
      ),
    );
  }
}

class _PlaceChips extends StatelessWidget {
  const _PlaceChips({required this.onPlace});

  final ValueChanged<String> onPlace;

  @override
  Widget build(BuildContext context) {
    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      child: Row(
        children: [
          _PlaceChip(
            icon: const _CasaIcon(size: 28),
            label: 'Casa',
            onTap: () => onPlace('Casa'),
          ),
          const SizedBox(width: 10),
          _PlaceChip(
            icon: const _CeasaIcon(size: 28),
            label: 'Ceasa',
            onTap: () => onPlace('Ceasa'),
          ),
          const SizedBox(width: 10),
          const _AddPlaceChip(),
        ],
      ),
    );
  }
}

class _PlaceChip extends StatelessWidget {
  const _PlaceChip({
    required this.icon,
    required this.label,
    required this.onTap,
  });

  final Widget icon;
  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: DecoratedBox(
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(22),
          border: Border.all(color: _line),
        ),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(8, 8, 8, 8),
          child: DecoratedBox(
            decoration: BoxDecoration(
              color: _chip,
              borderRadius: BorderRadius.circular(18),
            ),
            child: Padding(
              padding: const EdgeInsets.fromLTRB(12, 10, 16, 10),
              child: Row(
                children: [
                  icon,
                  const SizedBox(width: 8),
                  Text(
                    label,
                    style: const TextStyle(
                      color: _ink,
                      fontSize: 18,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _CasaIcon extends StatelessWidget {
  const _CasaIcon({required this.size});

  final double size;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      key: const Key('freight_casa_icon'),
      width: size,
      height: size,
      child: const CustomPaint(painter: _CasaPainter()),
    );
  }
}

class _CeasaIcon extends StatelessWidget {
  const _CeasaIcon({required this.size});

  final double size;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      key: const Key('freight_ceasa_icon'),
      width: size,
      height: size,
      child: const CustomPaint(painter: _CeasaPainter()),
    );
  }
}

Paint _iconStroke(double size) {
  return Paint()
    ..color = const Color(0xFF3A2A24)
    ..style = PaintingStyle.stroke
    ..strokeWidth = size * 0.075
    ..strokeJoin = StrokeJoin.round
    ..strokeCap = StrokeCap.round;
}

class _CasaPainter extends CustomPainter {
  const _CasaPainter();

  @override
  void paint(Canvas canvas, Size size) {
    final s = size.shortestSide;
    final stroke = _iconStroke(s);
    final body = RRect.fromRectAndRadius(
      Rect.fromLTWH(s * 0.18, s * 0.40, s * 0.64, s * 0.50),
      Radius.circular(s * 0.07),
    );
    final roof = Path()
      ..moveTo(s * 0.50, s * 0.06)
      ..lineTo(s * 0.95, s * 0.43)
      ..lineTo(s * 0.05, s * 0.43)
      ..close();
    final door = RRect.fromRectAndCorners(
      Rect.fromLTWH(s * 0.39, s * 0.56, s * 0.22, s * 0.34),
      topLeft: Radius.circular(s * 0.10),
      topRight: Radius.circular(s * 0.10),
    );

    canvas.drawRRect(body, Paint()..color = const Color(0xFFF8D0B0));
    canvas.drawRRect(body, stroke);
    canvas.drawPath(roof, Paint()..color = const Color(0xFFE86A5E));
    canvas.drawPath(roof, stroke);
    canvas.drawRRect(door, Paint()..color = const Color(0xFFD08A62));
    canvas.drawRRect(door, _iconStroke(s)..strokeWidth = s * 0.055);
  }

  @override
  bool shouldRepaint(covariant _CasaPainter oldDelegate) => false;
}

class _CeasaPainter extends CustomPainter {
  const _CeasaPainter();

  static const _orange = Color(0xFFE8893A);
  static const _deep = Color(0xFFE07A3D);
  static const _cream = Color(0xFFFFF6EC);

  @override
  void paint(Canvas canvas, Size size) {
    final s = size.shortestSide;
    final stroke = _iconStroke(s);
    final stall = RRect.fromRectAndRadius(
      Rect.fromLTWH(s * 0.14, s * 0.46, s * 0.72, s * 0.44),
      Radius.circular(s * 0.08),
    );
    final counter = RRect.fromRectAndRadius(
      Rect.fromLTWH(s * 0.22, s * 0.62, s * 0.56, s * 0.20),
      Radius.circular(s * 0.05),
    );
    final awning = Path()
      ..moveTo(s * 0.08, s * 0.42)
      ..quadraticBezierTo(s * 0.08, s * 0.54, s * 0.20, s * 0.54)
      ..quadraticBezierTo(s * 0.32, s * 0.54, s * 0.32, s * 0.42)
      ..quadraticBezierTo(s * 0.32, s * 0.54, s * 0.44, s * 0.54)
      ..quadraticBezierTo(s * 0.56, s * 0.54, s * 0.56, s * 0.42)
      ..quadraticBezierTo(s * 0.56, s * 0.54, s * 0.68, s * 0.54)
      ..quadraticBezierTo(s * 0.80, s * 0.54, s * 0.80, s * 0.42)
      ..quadraticBezierTo(s * 0.80, s * 0.54, s * 0.92, s * 0.54)
      ..quadraticBezierTo(s * 0.96, s * 0.50, s * 0.94, s * 0.40)
      ..lineTo(s * 0.84, s * 0.14)
      ..lineTo(s * 0.16, s * 0.14)
      ..lineTo(s * 0.06, s * 0.40)
      ..close();

    canvas.drawRRect(stall, Paint()..color = _orange);
    canvas.drawRRect(stall, stroke);
    canvas.drawRRect(counter, Paint()..color = _cream);
    canvas.drawRRect(counter, _iconStroke(s)..strokeWidth = s * 0.05);
    canvas.drawPath(awning, Paint()..color = _deep);
    canvas.save();
    canvas.clipPath(awning);
    for (final x in [0.22, 0.46, 0.70]) {
      canvas.drawRect(
        Rect.fromLTWH(s * x, s * 0.10, s * 0.12, s * 0.48),
        Paint()..color = _cream,
      );
    }
    canvas.restore();
    canvas.drawPath(awning, stroke);
  }

  @override
  bool shouldRepaint(covariant _CeasaPainter oldDelegate) => false;
}

class _AddPlaceChip extends StatelessWidget {
  const _AddPlaceChip();

  @override
  Widget build(BuildContext context) {
    return DecoratedBox(
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(22),
        border: Border.all(color: _line),
      ),
      child: const Padding(
        padding: EdgeInsets.all(8),
        child: DecoratedBox(
          decoration: BoxDecoration(
            color: _chip,
            borderRadius: BorderRadius.all(Radius.circular(18)),
          ),
          child: Padding(
            padding: EdgeInsets.symmetric(horizontal: 18, vertical: 10),
            child: Icon(Icons.add_rounded, color: _brand, size: 24),
          ),
        ),
      ),
    );
  }
}

class _CategoryRow extends StatelessWidget {
  const _CategoryRow();

  @override
  Widget build(BuildContext context) {
    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      child: Row(
        children: const [
          _CategoryChip(icon: Icons.bookmark_rounded, label: 'Salvos'),
          SizedBox(width: 8),
          _CategoryChip(icon: Icons.local_gas_station_rounded, label: 'Posto'),
          SizedBox(width: 8),
          _CategoryChip(icon: Icons.restaurant_rounded, label: 'Comida'),
          SizedBox(width: 8),
          _CategoryChip(
            icon: Icons.local_parking_rounded,
            label: 'Estacionamento',
          ),
        ],
      ),
    );
  }
}

class _CategoryChip extends StatelessWidget {
  const _CategoryChip({required this.icon, required this.label});

  final IconData icon;
  final String label;

  @override
  Widget build(BuildContext context) {
    return Container(
      constraints: const BoxConstraints(minWidth: 78),
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
      decoration: BoxDecoration(
        color: _field,
        borderRadius: BorderRadius.circular(18),
      ),
      child: Column(
        children: [
          Icon(icon, color: _brand, size: 22),
          const SizedBox(height: 6),
          Text(
            label,
            style: const TextStyle(
              color: _ink,
              fontSize: 12,
              fontWeight: FontWeight.w600,
            ),
          ),
        ],
      ),
    );
  }
}

class _SavedPlaceRow extends StatelessWidget {
  const _SavedPlaceRow({
    required this.icon,
    required this.title,
    required this.onTap,
  });

  final Widget icon;
  final String title;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 12),
        child: Row(
          children: [
            icon,
            const SizedBox(width: 14),
            Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  style: const TextStyle(
                    color: _ink,
                    fontSize: 17,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(height: 2),
                const Text(
                  'Definir uma vez e ir',
                  style: TextStyle(
                    color: _brand,
                    fontSize: 14,
                    fontWeight: FontWeight.w500,
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _RecentTile extends StatelessWidget {
  const _RecentTile({required this.title, required this.onTap, this.subtitle});

  final String title;
  final String? subtitle;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 14),
        child: Row(
          children: [
            const Icon(Icons.history_rounded, color: _ink, size: 26),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    title,
                    style: const TextStyle(
                      color: _ink,
                      fontSize: 18,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  if (subtitle != null) ...[
                    const SizedBox(height: 2),
                    Text(
                      subtitle!,
                      style: const TextStyle(color: _muted, fontSize: 15),
                    ),
                  ],
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
