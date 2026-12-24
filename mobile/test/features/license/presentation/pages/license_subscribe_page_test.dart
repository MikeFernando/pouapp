import 'package:dartz/dartz.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';
import 'package:pouapp/core/usecases/usecase.dart';
import 'package:pouapp/features/auth/domain/entities/user.dart';
import 'package:pouapp/features/auth/domain/usecases/get_current_user.dart';
import 'package:pouapp/features/auth/domain/usecases/login.dart';
import 'package:pouapp/features/auth/domain/usecases/logout.dart';
import 'package:pouapp/features/auth/domain/usecases/register_account.dart';
import 'package:pouapp/features/auth/domain/usecases/update_user_name.dart';
import 'package:pouapp/features/auth/presentation/bloc/auth_bloc.dart';
import 'package:pouapp/features/auth/presentation/bloc/auth_event.dart';
import 'package:pouapp/features/license/domain/repositories/license_repository.dart';
import 'package:pouapp/features/license/domain/usecases/check_license.dart';
import 'package:pouapp/features/license/presentation/bloc/license_bloc.dart';
import 'package:pouapp/features/license/presentation/pages/license_subscribe_page.dart';

class MockLogin extends Mock implements Login {}

class MockRegisterAccount extends Mock implements RegisterAccount {}

class MockGetCurrentUser extends Mock implements GetCurrentUser {}

class MockLogout extends Mock implements Logout {}

class MockUpdateUserName extends Mock implements UpdateUserName {}

class MockCheckLicense extends Mock implements CheckLicense {}

class MockLicenseRepository extends Mock implements LicenseRepository {}

void main() {
  setUpAll(() {
    registerFallbackValue(const NoParams());
  });

  testWidgets('new account sees the subscription paywall', (tester) async {
    final getCurrentUser = MockGetCurrentUser();
    when(() => getCurrentUser(any())).thenAnswer(
      (_) async =>
          const Right(User(id: 'user-1', name: 'Ana', email: 'ana@pouapp.dev')),
    );

    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(
      MaterialApp(
        home: MultiBlocProvider(
          providers: [
            BlocProvider(
              create: (_) => AuthBloc(
                login: MockLogin(),
                registerAccount: MockRegisterAccount(),
                getCurrentUser: getCurrentUser,
                logout: MockLogout(),
                updateUserName: MockUpdateUserName(),
              )..add(const AuthSessionRequested()),
            ),
            BlocProvider(
              create: (_) => LicenseBloc(
                checkLicense: MockCheckLicense(),
                repository: MockLicenseRepository(),
              ),
            ),
          ],
          child: const LicenseSubscribePage(),
        ),
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 50));

    expect(find.text('Assine o PouApp'), findsOneWidget);
    expect(find.text('Assinatura mensal'), findsOneWidget);
    expect(find.text('Renovação automática'), findsOneWidget);
    expect(find.text('Assinar com a Apple'), findsOneWidget);
    expect(find.text('Restaurar compra'), findsOneWidget);
    expect(find.text('Serviço\nindisponível'), findsNothing);
    expect(find.text('ACESSO PAUSADO'), findsNothing);
  });
}
