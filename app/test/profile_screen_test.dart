import 'package:dona_galleta/features/profile/profile_screen.dart';
import 'package:dona_galleta/repositories/profile_repository.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';

/// Records the calls the screen makes instead of talking to the API / Auth.
class _FakeProfileRepository implements ProfileRepository {
  final calls = <String>[];

  @override
  Future<Profile> updateProfile({
    String? fullName,
    String? phone,
    DateTime? birthDate,
  }) async {
    calls.add(
      'update $fullName|$phone${birthDate == null ? '' : '|${isoDate(birthDate)}'}',
    );
    return Profile(id: 'u1', isAdmin: false, fullName: fullName, phone: phone);
  }

  @override
  Future<void> changePassword({
    required String currentPassword,
    required String newPassword,
  }) async => calls.add('password $currentPassword>$newPassword');

  @override
  Future<void> sendPasswordReset(String email) async =>
      calls.add('reset $email');

  @override
  Future<void> deleteAccount({required String password}) async =>
      calls.add('delete $password');

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

void main() {
  late _FakeProfileRepository repository;

  Future<void> pumpProfile(WidgetTester tester, {bool isAdmin = false}) async {
    tester.view.physicalSize = const Size(800, 2000);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    repository = _FakeProfileRepository();
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          profileProvider.overrideWith(
            (ref) async => Profile(
              id: 'u1',
              isAdmin: isAdmin,
              email: 'ana@example.com',
              fullName: 'Ana',
            ),
          ),
          profileRepositoryProvider.overrideWithValue(repository),
        ],
        child: MaterialApp.router(
          routerConfig: GoRouter(
            initialLocation: '/profile',
            routes: [
              GoRoute(
                path: '/',
                builder: (_, _) => const Scaffold(body: Text('Inicio')),
              ),
              GoRoute(
                path: '/profile',
                builder: (_, _) => const Scaffold(
                  body: SingleChildScrollView(child: ProfileScreen()),
                ),
              ),
            ],
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  Finder field(String label) =>
      find.ancestor(of: find.text(label), matching: find.byType(TextField));

  testWidgets('email is shown but not editable', (tester) async {
    await pumpProfile(tester);
    final email = tester.widget<TextField>(field('Email'));
    expect(email.controller?.text ?? '', 'ana@example.com');
    expect(email.enabled, isFalse);
    expect(find.text('El email no se puede modificar.'), findsOneWidget);
  });

  testWidgets('saves name and phone, rejecting an invalid phone', (
    tester,
  ) async {
    await pumpProfile(tester);
    await tester.enterText(field('Nombre'), '  Ana López ');
    await tester.enterText(field('Teléfono'), 'abc');
    await tester.tap(find.text('Guardar'));
    await tester.pumpAndSettle();
    expect(find.text('Teléfono no válido'), findsOneWidget);
    expect(repository.calls, isEmpty);

    await tester.enterText(field('Teléfono'), '+34 600 123 456');
    await tester.tap(find.text('Guardar'));
    await tester.pumpAndSettle();
    expect(repository.calls, ['update Ana López|+34 600 123 456']);
  });

  Future<void> pick(WidgetTester tester, String label, String option) async {
    await tester.tap(find.widgetWithText(DropdownButtonFormField<int>, label));
    await tester.pumpAndSettle();
    await tester.tap(find.text(option).last);
    await tester.pumpAndSettle();
  }

  testWidgets('birthday: explains the treat, needs day, month and year', (
    tester,
  ) async {
    await pumpProfile(tester);
    expect(
      find.textContaining('beneficios o descuentos especiales'),
      findsOneWidget,
    );

    await pick(tester, 'Día', '31');
    await tester.tap(find.text('Guardar'));
    await tester.pumpAndSettle();
    expect(find.text('Falta'), findsNWidgets(2)); // month and year
    expect(repository.calls, isEmpty);

    // February keeps the day within the month: 31 becomes 29.
    await pick(tester, 'Mes', 'febrero');
    await pick(tester, 'Año', '2000');
    await tester.tap(find.text('Guardar'));
    await tester.pumpAndSettle();
    expect(repository.calls, ['update Ana||2000-02-29']);

    await tester.tap(find.text('Quitar fecha de nacimiento'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Guardar'));
    await tester.pumpAndSettle();
    expect(repository.calls.last, 'update Ana|');
  });

  testWidgets('password change needs matching new passwords', (tester) async {
    await pumpProfile(tester);
    await tester.enterText(field('Contraseña actual'), 'old-secret');
    await tester.enterText(field('Nueva contraseña'), 'new-secret');
    await tester.enterText(field('Repite la nueva contraseña'), 'other');
    await tester.tap(find.widgetWithText(FilledButton, 'Cambiar contraseña'));
    await tester.pumpAndSettle();
    expect(find.text('Las contraseñas no coinciden'), findsOneWidget);
    expect(repository.calls, isEmpty);

    await tester.enterText(field('Repite la nueva contraseña'), 'new-secret');
    await tester.tap(find.widgetWithText(FilledButton, 'Cambiar contraseña'));
    await tester.pumpAndSettle();
    expect(repository.calls, ['password old-secret>new-secret']);
  });

  testWidgets('recovery sends the link to the account email', (tester) async {
    await pumpProfile(tester);
    await tester.tap(find.text('Enviar enlace'));
    await tester.pumpAndSettle();
    expect(repository.calls, ['reset ana@example.com']);
  });

  const consentProof =
      'Si alguna vez aceptaste recibir novedades y ofertas por email, '
      'guardaremos la prueba de ese permiso durante 3 años.';

  testWidgets('says what is kept after deleting the account', (tester) async {
    await pumpProfile(tester);
    expect(find.textContaining(consentProof), findsOneWidget);
  });

  testWidgets('deleting the account asks for the password', (tester) async {
    await pumpProfile(tester);
    await tester.tap(find.text('Eliminar mi cuenta'));
    await tester.pumpAndSettle();
    final confirm = find.widgetWithText(FilledButton, 'Eliminar');
    expect(tester.widget<FilledButton>(confirm).onPressed, isNull);

    await tester.enterText(field('Contraseña'), 'secret');
    await tester.pump();
    await tester.tap(confirm);
    await tester.pumpAndSettle();
    expect(repository.calls, ['delete secret']);
    expect(find.text('Inicio'), findsOneWidget);
    expect(find.text('Tu cuenta se ha eliminado.'), findsOneWidget);
  });

  testWidgets('admins cannot delete their account', (tester) async {
    await pumpProfile(tester, isAdmin: true);
    final button = find.widgetWithText(OutlinedButton, 'Eliminar mi cuenta');
    expect(tester.widget<OutlinedButton>(button).onPressed, isNull);
    expect(find.textContaining(consentProof), findsNothing);
  });

  test('validatePhone', () {
    expect(validatePhone(''), isNull);
    expect(validatePhone('+34 600 123 456'), isNull);
    expect(validatePhone('(91) 123-4567'), isNull);
    expect(validatePhone('abc'), isNotNull);
    expect(validatePhone('123'), isNotNull);
  });
}
