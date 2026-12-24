import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pouapp/features/auth/presentation/pages/welcome_page.dart';

void main() {
  testWidgets('shows the single welcome screen and opens login', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(320, 568);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    var openedLogin = false;
    await tester.pumpWidget(
      MaterialApp(home: WelcomePage(onOrderNow: () => openedLogin = true)),
    );
    await tester.pump();

    expect(find.text('PouApp'), findsOneWidget);
    expect(find.textContaining('GESTÃO'), findsOneWidget);
    expect(find.textContaining('HORT FRUIT'), findsOneWidget);
    expect(
      find.textContaining('Clientes, vendas e recebimentos'),
      findsOneWidget,
    );
    expect(find.text('COMEÇAR'), findsNothing);
    expect(find.text('JÁ TENHO CONTA'), findsNothing);
    expect(find.byType(PageView), findsNothing);

    await tester.ensureVisible(find.byKey(const Key('welcome_order_now')));
    await tester.pump();
    await tester.tap(find.byKey(const Key('welcome_order_now')));
    await tester.pump();

    expect(openedLogin, isTrue);
  });

  testWidgets(
    'keeps the login action reachable on a short screen with large text',
    (tester) async {
      tester.view.physicalSize = const Size(320, 568);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      await tester.pumpWidget(
        MaterialApp(
          builder: (context, child) {
            return MediaQuery(
              data: MediaQuery.of(context)
                  .copyWith(textScaler: const TextScaler.linear(1.8)),
              child: child!,
            );
          },
          home: WelcomePage(onOrderNow: () {}),
        ),
      );
      await tester.pump();

      await tester.ensureVisible(find.byKey(const Key('welcome_order_now')));
      await tester.pump();

      expect(find.byKey(const Key('welcome_order_now')), findsOneWidget);
      expect(find.text('Login'), findsOneWidget);
    },
  );
}
