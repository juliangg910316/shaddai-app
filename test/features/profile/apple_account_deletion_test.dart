import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shaddai/data/repositories/account_repository.dart';
import 'package:shaddai/features/profile/providers/account_deletion_provider.dart';
import 'package:shaddai/l10n/app_localizations.dart';

import '../../helpers/fake_auth.dart';
import '../../helpers/fake_booking.dart';
import '../../helpers/fake_session.dart';
import '../../helpers/pump_web_app.dart';

/// Sesión de Apple: anota en [log] cada paso, en orden.
class _AppleAuth extends FakeAuthRepository {
  _AppleAuth(
    this.log, {
    this.code = 'apple-code',
    this.reauthError,
    this.revokeError,
  });

  final List<String> log;

  /// Lo que da la nueva entrada; `null` si la persona la cancela.
  final String? code;
  final Object? reauthError;
  final Object? revokeError;

  @override
  bool get signedInWithApple => true;

  @override
  Future<String?> reauthenticateWithAppleForDeletion() async {
    log.add('reauth');
    if (reauthError case final error?) throw error;
    return code;
  }

  @override
  Future<void> revokeAppleToken(String authorizationCode) async {
    log.add('revoke:$authorizationCode');
    if (revokeError case final error?) throw error;
  }
}

class _LoggingAccounts extends FakeAccountRepository {
  _LoggingAccounts(this.log);

  final List<String> log;

  @override
  Future<AccountDeletionFailure?> deleteAccount() {
    log.add('delete');
    return super.deleteAccount();
  }
}

/// Borrar una cuenta de Apple (spec 013, RF-25; plan D-6, cambio del
/// 2026-11-26): en la app de iOS se retira el acceso antes de borrar; en
/// Android y la web se borra igual y se explica cómo quitarlo.
void main() {
  final dialog = find.byType(AlertDialog);
  Finder inDialog(Finder finder) =>
      find.descendant(of: dialog, matching: finder);
  final appleNote = inDialog(find.textContaining('appleid.apple.com'));
  const failed = 'No se pudo eliminar la cuenta. Inténtalo de nuevo.';

  late List<String> log;
  late _LoggingAccounts accounts;

  setUp(() {
    log = [];
    accounts = _LoggingAccounts(log);
  });

  Future<void> pump(
    WidgetTester tester,
    FakeAuthRepository auth, {
    bool web = false,
    String language = 'es',
  }) async {
    final overrides = [
      ...bookingScheduleOverrides(bookings: FakeBookingRepository(mine: [])),
      accountRepositoryProvider.overrideWithValue(accounts),
    ];
    final stored = {'language': language};
    if (web) {
      await pumpWebApp(
        tester,
        location: '/profile',
        user: testClient,
        appointments: null,
        stored: stored,
        authRepository: auth,
        overrides: overrides,
      );
    } else {
      await pumpMobileApp(
        tester,
        location: '/profile',
        user: testClient,
        appointments: null,
        stored: stored,
        authRepository: auth,
        overrides: overrides,
      );
    }
  }

  Future<void> tap(WidgetTester tester, Finder finder) async {
    await tester.ensureVisible(finder);
    await tester.pumpAndSettle();
    await tester.tap(finder);
    await tester.pumpAndSettle();
  }

  Future<void> openDialog(WidgetTester tester) =>
      tap(tester, find.byKey(const ValueKey('profile-delete-account')));

  Future<void> confirm(WidgetTester tester) async {
    await tester.tap(inDialog(find.text('CONTINUAR')));
    await tester.pumpAndSettle();
    await tester.enterText(inDialog(find.byType(TextField)), 'ELIMINAR');
    await tester.pump();
    await tester.tap(inDialog(find.text('ELIMINAR MI CUENTA')));
    await tester.pumpAndSettle();
  }

  group('app de iOS', () {
    testWidgets('vuelve a entrar, retira el acceso y después borra, en ese '
        'orden', (tester) async {
      debugDefaultTargetPlatformOverride = TargetPlatform.iOS;
      await pump(tester, _AppleAuth(log));
      await openDialog(tester);
      expect(appleNote, findsNothing);
      await confirm(tester);
      expect(log, ['reauth', 'revoke:apple-code', 'delete']);
      expect(dialog, findsNothing);
      debugDefaultTargetPlatformOverride = null;
    });

    testWidgets('si cancela la nueva entrada, no se retira ni se borra nada, '
        'sin aviso', (tester) async {
      debugDefaultTargetPlatformOverride = TargetPlatform.iOS;
      await pump(tester, _AppleAuth(log, code: null));
      await openDialog(tester);
      await confirm(tester);
      expect(log, ['reauth']);
      expect(accounts.calls, 0);
      expect(dialog, findsOneWidget);
      expect(inDialog(find.text(failed)), findsNothing);
      debugDefaultTargetPlatformOverride = null;
    });

    testWidgets('si la retirada falla, no se borra y da el aviso de siempre', (
      tester,
    ) async {
      debugDefaultTargetPlatformOverride = TargetPlatform.iOS;
      await pump(tester, _AppleAuth(log, revokeError: Exception('apple')));
      await openDialog(tester);
      await confirm(tester);
      expect(log, ['reauth', 'revoke:apple-code']);
      expect(accounts.calls, 0);
      expect(inDialog(find.text(failed)), findsOneWidget);
      debugDefaultTargetPlatformOverride = null;
    });

    testWidgets('cerrar Apple con su código de error también cancela', (
      tester,
    ) async {
      debugDefaultTargetPlatformOverride = TargetPlatform.iOS;
      await pump(
        tester,
        _AppleAuth(log, reauthError: FirebaseAuthException(code: 'canceled')),
      );
      await openDialog(tester);
      await confirm(tester);
      expect(log, ['reauth']);
      expect(accounts.calls, 0);
      expect(inDialog(find.text(failed)), findsNothing);
      debugDefaultTargetPlatformOverride = null;
    });

    testWidgets('si la nueva entrada falla, no se borra y da el aviso', (
      tester,
    ) async {
      debugDefaultTargetPlatformOverride = TargetPlatform.iOS;
      await pump(tester, _AppleAuth(log, reauthError: Exception('red')));
      await openDialog(tester);
      await confirm(tester);
      expect(log, ['reauth']);
      expect(accounts.calls, 0);
      expect(inDialog(find.text(failed)), findsOneWidget);
      debugDefaultTargetPlatformOverride = null;
    });
  });

  for (final web in [false, true]) {
    final platform = web ? 'web' : 'Android';
    testWidgets('$platform: se borra sin volver a entrar ni retirar, y explica '
        'appleid.apple.com', (tester) async {
      await pump(tester, _AppleAuth(log), web: web);
      await openDialog(tester);
      expect(appleNote, findsOneWidget);
      await confirm(tester);
      expect(log, ['delete']);
      expect(dialog, findsNothing);
    });
  }

  testWidgets('la explicación también en portugués', (tester) async {
    await pump(tester, _AppleAuth(log), language: 'pt');
    await openDialog(tester);
    final pt = lookupAppLocalizations(const Locale('pt'));
    expect(inDialog(find.text(pt.deleteAccountAppleNote)), findsOneWidget);
    expect(pt.deleteAccountAppleNote, contains('appleid.apple.com'));
  });

  testWidgets('una cuenta de Google no ve la explicación ni vuelve a entrar', (
    tester,
  ) async {
    await pump(tester, FakeAuthRepository());
    await openDialog(tester);
    expect(appleNote, findsNothing);
    await confirm(tester);
    expect(log, ['delete']);
  });

  test('la página de borrado dice lo mismo, en ES y PT', () {
    for (final language in ['es', 'pt']) {
      final l10n = lookupAppLocalizations(Locale(language));
      expect(l10n.legalDeleteDeletedBody, contains('appleid.apple.com'));
    }
  });
}
