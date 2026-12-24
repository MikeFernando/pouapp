import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pouapp/app/business_look.dart';
import 'package:pouapp/app/business_theme_scope.dart';
import 'package:pouapp/app/pou_app_colors.dart';
import 'package:pouapp/features/auth/domain/entities/user.dart';
import 'package:pouapp/features/business/data/datasources/business_theme_store.dart';
import 'package:pouapp/features/business/domain/entities/business_setup.dart';
import 'package:pouapp/features/workspace/presentation/widgets/pou_drawer_3d.dart';
import 'package:pouapp/features/workspace/presentation/widgets/theme_selector.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('theme names follow the business type labels', () {
    expect(
      pouThemeLabel(PouChrome.botanical),
      businessKindLabel(BusinessKind.hortifruti),
    );
    expect(
      pouThemeLabel(PouChrome.cleaning),
      businessKindLabel(BusinessKind.cleaning),
    );
    expect(
      pouThemeLabel(PouChrome.meals),
      businessKindLabel(BusinessKind.meals),
    );
    expect(
      pouThemeLabel(PouChrome.pizzas),
      businessKindLabel(BusinessKind.pizzas),
    );
    expect(pouSelectableThemes, [
      PouChrome.botanical,
      PouChrome.cleaning,
      PouChrome.meals,
      PouChrome.pizzas,
      PouChrome.snacks,
      PouChrome.cakes,
    ]);
    expect(pouThemeLetter(PouChrome.botanical), 'H');
    expect(pouThemeLetter(PouChrome.cleaning), 'L');
    expect(pouThemeLetter(PouChrome.meals), 'M');
    expect(pouThemeLetter(PouChrome.pizzas), 'P');
    expect(pouThemeLetter(PouChrome.snacks), 'X');
    expect(pouThemeLetter(PouChrome.cakes), 'B');
    expect(
      pouThemeLabel(PouChrome.snacks),
      businessKindLabel(BusinessKind.snacks),
    );
    expect(
      pouThemeLabel(PouChrome.cakes),
      businessKindLabel(BusinessKind.cakes),
    );
  });

  testWidgets(
    'starts from the business type and keeps the eye row independent',
    (tester) async {
      final themes = await _store();
      await _pump(tester, themes);

      expect(find.text('H'), findsNothing);
      expect(find.byIcon(Icons.keyboard_arrow_down_rounded), findsNothing);
      expect(find.bySemanticsLabel('Abrir menu'), findsOneWidget);
      expect(
        tester.getSize(find.byKey(const Key('profile_avatar'))),
        const Size(40, 40),
      );
      expect(
        tester.widget<ColoredBox>(find.byKey(const Key('chrome'))).color,
        pouLeafChrome,
      );
    },
  );

  testWidgets('the profile photo opens the 3D menu without business options', (
    tester,
  ) async {
    final themes = await _store();
    await _pump(tester, themes);

    expect(
      tester
          .widget<Transform>(find.byKey(const Key('pou_drawer_front')))
          .transform
          .isIdentity(),
      isTrue,
    );

    await tester.tap(find.byKey(const Key('theme_selector')));
    await tester.pumpAndSettle();

    expect(
      tester
          .widget<Transform>(find.byKey(const Key('pou_drawer_front')))
          .transform
          .isIdentity(),
      isFalse,
    );
    expect(find.text('ALTERNAR NEGÓCIO'), findsNothing);
    expect(find.text('Produtos de limpeza'), findsNothing);
    expect(find.text('Marmitas'), findsNothing);
    expect(find.text('Pizzas'), findsNothing);
    expect(find.text('Lanches'), findsNothing);
    expect(find.text('Bolos de pote'), findsNothing);
    expect(find.text('MEU PERFIL'), findsOneWidget);
    expect(find.text('Alterar foto do perfil'), findsOneWidget);
    expect(find.byKey(const Key('profile_menu_settings')), findsOneWidget);
    expect(find.text('Empréstimos'), findsOneWidget);
    expect(find.text('Fretes'), findsOneWidget);
    expect(find.byKey(const Key('profile_menu_logout')), findsOneWidget);
    expect(
      tester.widget<Text>(find.text('Sair da conta')).style?.color,
      Colors.black,
    );
    expect(
      tester.widget<Text>(find.text('Excluir conta')).style?.color,
      const Color(0xFFB42318),
    );

    await tester.tap(find.byKey(const Key('profile_menu_loans')));
    await tester.pumpAndSettle();
    expect(find.text('Nenhum empréstimo cadastrado.'), findsOneWidget);

    await tester.pageBack();
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('theme_selector')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('profile_menu_freight')));
    await tester.pumpAndSettle();
    expect(find.text('Rota ativa'), findsOneWidget);
    await tester.scrollUntilVisible(
      find.text('Levar para Curitiba'),
      120,
      scrollable: find.descendant(
        of: find.byKey(const Key('freight_scroll')),
        matching: find.byType(Scrollable),
      ),
    );
    expect(find.text('Levar para Curitiba'), findsOneWidget);
    expect(find.text('O que você quer transportar?'), findsNothing);
    expect(find.text('Montana prata'), findsNothing);
    expect(find.text('Solicitar frete'), findsNothing);
  });

  testWidgets('a saved cleaning theme stays on the hortifruti chrome', (
    tester,
  ) async {
    final themes = await _store();
    await themes.save('biz-1', PouChrome.cleaning);
    await _pump(tester, themes);

    expect(find.byKey(const Key('profile_avatar')), findsOneWidget);
    expect(find.text('H'), findsNothing);
    expect(find.bySemanticsLabel('Abrir menu'), findsOneWidget);
    expect(
      tester.widget<ColoredBox>(find.byKey(const Key('chrome'))).color,
      pouLeafChrome,
    );
  });
}

Future<BusinessThemeStore> _store() async {
  SharedPreferences.setMockInitialValues({});
  final prefs = await SharedPreferences.getInstance();
  return BusinessThemeStore(sharedPreferences: prefs);
}

Future<void> _pump(
  WidgetTester tester,
  BusinessThemeStore themes, {
  String userId = 'biz-1',
  PouChrome fallback = PouChrome.botanical,
  double width = 360,
}) async {
  await tester.pumpWidget(
    MaterialApp(
      home: BusinessThemeScope(
        userId: userId,
        fallback: fallback,
        suggestions: const [],
        child: PouDrawer3D(
          user: User(id: userId, name: 'Mike', email: 'mike@pou.app'),
          child: Scaffold(
            body: Align(
              alignment: Alignment.topLeft,
              child: SizedBox(
                width: width,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    ThemeSelector(userId: userId),
                    Builder(
                      builder: (context) => ColoredBox(
                        key: const Key('chrome'),
                        color: pouChromeColor(context),
                        child: const SizedBox(width: 4, height: 4),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    ),
  );
  await tester.pump();
}
