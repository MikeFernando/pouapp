import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pouapp/features/workspace/domain/freight_route.dart';
import 'package:pouapp/features/workspace/presentation/pages/freight_page.dart';

void main() {
  testWidgets('freight route keeps one direction selected', (tester) async {
    await _pump(tester);

    expect(find.text('Levar para Curitiba'), findsOneWidget);
    expect(find.text('Trazer para Apiaí'), findsOneWidget);
    expect(find.text('O que você quer transportar?'), findsNothing);
    expect(find.text('Montana prata'), findsNothing);
    expect(find.text('Solicitar frete'), findsNothing);

    await tester.tap(find.byKey(const Key('freight_direction_apiai')));
    await tester.pumpAndSettle();

    final apiai = tester.widget<Semantics>(
      find.byWidgetPredicate(
        (widget) =>
            widget is Semantics &&
            widget.properties.label == 'Trazer para Apiaí',
      ),
    );
    expect(apiai.properties.selected, isTrue);
  });

  testWidgets(
    'freight screen keeps the Montana photo and hides the shell bar',
    (tester) async {
      await _pump(tester);
      tester.view.padding = const FakeViewPadding(top: 47, bottom: 34);
      tester.view.viewPadding = const FakeViewPadding(top: 47, bottom: 34);
      await tester.pumpWidget(const MaterialApp(home: FreightPage()));
      await tester.pumpAndSettle();

      final photo = tester.getSize(
        find.byWidgetPredicate(
          (widget) =>
              widget is Image &&
              widget.image is AssetImage &&
              (widget.image as AssetImage).assetName ==
                  'assets/images/pouapp-montana-prata.jpg',
        ),
      );
      expect(photo.height, greaterThan(140));
      expect(photo.width / photo.height, lessThan(1.9));
      expect(find.text('Home'), findsNothing);
      expect(find.byKey(const Key('workspace_nav')), findsNothing);
    },
  );

  testWidgets('destination sheet sits below the direction buttons', (
    tester,
  ) async {
    await _pump(tester);

    expect(find.text('Para onde?'), findsOneWidget);
    expect(find.text('Casa'), findsOneWidget);
    expect(find.text('Ceasa'), findsOneWidget);
    expect(find.text('Trabalho'), findsNothing);
    expect(find.byKey(const Key('freight_casa_icon')), findsOneWidget);
    expect(find.byKey(const Key('freight_ceasa_icon')), findsOneWidget);
    expect(find.byIcon(Icons.storefront_rounded), findsNothing);
    expect(find.text('Recentes'), findsOneWidget);

    final buttonsBottom = tester
        .getBottomLeft(find.byKey(const Key('freight_direction_curitiba')))
        .dy;
    final sheetTop = tester
        .getTopLeft(find.byKey(const Key('freight_destination_sheet')))
        .dy;
    expect(sheetTop, greaterThan(buttonsBottom));
    expect(sheetTop - buttonsBottom, lessThan(24));
  });

  testWidgets('search tap expands the sheet below the top safe area', (
    tester,
  ) async {
    await _pump(tester);
    tester.view.padding = const FakeViewPadding(top: 47, bottom: 34);
    tester.view.viewPadding = const FakeViewPadding(top: 47, bottom: 34);
    await tester.pumpWidget(const MaterialApp(home: FreightPage()));
    await tester.pumpAndSettle();

    await tester.tap(find.byKey(const Key('freight_destination_search')));
    await tester.pumpAndSettle();

    final sheetTop = tester
        .getTopLeft(find.byKey(const Key('freight_destination_sheet')))
        .dy;
    expect(sheetTop, closeTo(47, 1));
    expect(find.text('Salvos'), findsOneWidget);
    expect(find.text('Ceasa'), findsOneWidget);
    expect(find.text('Trabalho'), findsNothing);
    expect(find.text('Definir uma vez e ir'), findsNWidgets(2));
    expect(
      tester
          .widget<TextField>(
            find.byKey(const Key('freight_destination_search')),
          )
          .focusNode
          ?.hasFocus,
      isTrue,
    );
  });

  testWidgets('dragging the sheet up expands it below the top safe area', (
    tester,
  ) async {
    await _pump(tester);
    tester.view.padding = const FakeViewPadding(top: 47, bottom: 34);
    tester.view.viewPadding = const FakeViewPadding(top: 47, bottom: 34);
    await tester.pumpWidget(const MaterialApp(home: FreightPage()));
    await tester.pumpAndSettle();

    await tester.drag(
      find.byKey(const Key('freight_destination_list')),
      const Offset(0, -280),
    );
    await tester.pumpAndSettle();

    final sheetTop = tester
        .getTopLeft(find.byKey(const Key('freight_destination_sheet')))
        .dy;
    expect(sheetTop, closeTo(47, 1));
  });

  testWidgets('tapping a recent address opens the navigation map', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(
      const MaterialApp(
        home: FreightPage(routes: _FakeRoutes(), mapTiles: false),
      ),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.byKey(const Key('freight_destination_search')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('970 Rua José'));
    await tester.pumpAndSettle();

    expect(find.byKey(const Key('freight_navigation')), findsOneWidget);
    expect(find.text('R. do Orfanato'), findsWidgets);
    expect(find.textContaining('min'), findsWidgets);

    await tester.tap(find.byKey(const Key('freight_navigation_eta')));
    await tester.pumpAndSettle();
    expect(find.text('Re-center'), findsOneWidget);

    await tester.tap(find.byKey(const Key('freight_navigation_recenter')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('freight_navigation_eta')), findsOneWidget);

    await tester.drag(find.byType(FlutterMap), const Offset(40, -90));
    await tester.pumpAndSettle();
    expect(find.text('Recentralizar'), findsOneWidget);

    await tester.tap(find.byKey(const Key('freight_navigation_follow')));
    await tester.pumpAndSettle();
    expect(find.text('Recentralizar'), findsNothing);
  });

  testWidgets('tapping Casa opens the in-app navigation map', (tester) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(
      const MaterialApp(
        home: FreightPage(routes: _FakeRoutes(), mapTiles: false),
      ),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.text('Casa'));
    await tester.pumpAndSettle();

    expect(find.byKey(const Key('freight_navigation')), findsOneWidget);
    expect(find.byKey(const Key('freight_navigation_back')), findsOneWidget);

    await tester.tap(find.byKey(const Key('freight_navigation_back')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('freight_navigation')), findsNothing);
    expect(find.text('Para onde?'), findsOneWidget);
  });
}

class _FakeRoutes implements FreightRouteLookup {
  const _FakeRoutes();

  @override
  Future<FreightRoute> resolve(
    String query, {
    FreightLatLng? origin,
    FreightLatLng? destination,
    String? destinationLabel,
  }) async {
    return const FreightRoute(
      query: '970 Rua José',
      destinationLabel: 'R. do Orfanato',
      headerStreet: 'R. do Orfanato',
      origin: FreightLatLng(-24.5094, -48.8426),
      destination: FreightLatLng(-24.5137, -48.8535),
      points: [
        FreightLatLng(-24.5094, -48.8426),
        FreightLatLng(-24.5137, -48.8535),
      ],
      distanceMeters: 3700,
      durationSeconds: 660,
      steps: [
        FreightRouteStep(
          street: 'R. do Orfanato',
          maneuver: 'left',
          distanceMeters: 0,
          location: FreightLatLng(-24.5094, -48.8426),
        ),
      ],
    );
  }

  @override
  Future<List<FreightPlace>> search(String query) async => const [];
}

Future<void> _pump(WidgetTester tester) async {
  tester.view.physicalSize = const Size(390, 844);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);

  await tester.pumpWidget(const MaterialApp(home: FreightPage()));
  await tester.pumpAndSettle();
}
