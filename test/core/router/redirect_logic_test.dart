import 'package:flutter_test/flutter_test.dart';
import 'package:shaddai/core/router/redirect_logic.dart';

/// Estados de sesión de la tabla.
enum _Session {
  /// Sin sesión.
  none,

  /// Con sesión, cargando su ficha de Firestore.
  loading,

  /// Con sesión y el perfil incompleto: sin WhatsApp o, con Apple, sin
  /// nombre (spec 013, RF-23).
  noPhone,

  /// Clienta con sesión y WhatsApp.
  client,

  /// Admin con sesión y WhatsApp.
  admin,
}

String? _redirect(
  String location, {
  required bool isWeb,
  _Session session = _Session.none,
}) {
  final uri = Uri.parse(location);
  return resolveRedirect(
    RedirectInput(
      isWeb: isWeb,
      path: uri.path,
      query: uri.queryParameters,
      isLoggedIn: session != _Session.none,
      isUserLoading: session == _Session.loading,
      needsProfile: session == _Session.noPhone,
      isAdmin: session == _Session.admin,
    ),
  );
}

void main() {
  group('móvil (spec 003)', () {
    final cases = <(String, _Session, String?)>[
      // Sin sesión no se redirige: Reservas muestra su aviso de inicio de
      // sesión dentro de la pestaña (RF-16).
      ('/home', _Session.none, null),
      ('/services', _Session.none, null),
      ('/profile', _Session.none, null),
      ('/booking', _Session.none, null),
      ('/login', _Session.none, null),
      ('/admin', _Session.none, null),
      // Ficha cargando: no se redirige con datos incompletos.
      ('/login', _Session.loading, null),
      ('/booking', _Session.loading, null),
      // Sin WhatsApp: a la captura, y después de vuelta a donde estaba
      // (RF-17).
      ('/home', _Session.noPhone, '/capture_phone?next=%2Fhome'),
      ('/booking', _Session.noPhone, '/capture_phone?next=%2Fbooking'),
      ('/profile', _Session.noPhone, '/capture_phone?next=%2Fprofile'),
      ('/login', _Session.noPhone, '/capture_phone?next=%2Fhome'),
      ('/capture_phone', _Session.noPhone, null),
      ('/capture_phone?next=/booking', _Session.noPhone, null),
      // Con sesión completa: login y captura llevan al destino pedido o a
      // Inicio.
      ('/login', _Session.client, '/home'),
      ('/capture_phone', _Session.client, '/home'),
      ('/capture_phone?next=/booking', _Session.client, '/booking'),
      ('/login?next=/profile', _Session.client, '/profile'),
      ('/capture_phone?next=https://x.com', _Session.client, '/home'),
      ('/booking', _Session.client, null),
      ('/profile', _Session.client, null),
      // Sin guarda de admin en móvil (spec 002, D-10).
      ('/admin', _Session.client, null),
      ('/admin', _Session.admin, null),
    ];

    for (final (location, session, expected) in cases) {
      test('$location (${session.name}) → $expected', () {
        expect(_redirect(location, isWeb: false, session: session), expected);
      });
    }

    for (final next in [
      '/home',
      '/services',
      '/booking',
      '/profile',
      '/admin',
      '/admin/users',
      '/admin/settings',
      '/admin/services',
      '/admin/closures',
      '/admin/closures/new',
      '/admin/shop',
      '/admin/shop/new',
      '/admin/shop/p1',
      '/admin/shop/p1/edit',
      '/admin/shop/0b8e-4f1a_X/edit',
      '/admin/shop/invoices',
      '/admin/shop/invoices/new',
      '/admin/shop/invoices/inv-1',
      '/admin/shop/invoices/0b8e-4f1a_X',
      '/admin/appointments/t1/edit',
      '/admin/appointments/0b8e-4f1a_X/edit',
    ]) {
      test('safeNext acepta $next en móvil', () {
        expect(safeNext(next, isWeb: false), next);
      });
    }

    for (final next in [null, '', '/', '/login', '//x.com', 'https://x.com']) {
      test('safeNext cambia ${next ?? 'null'} por /home en móvil', () {
        expect(safeNext(next, isWeb: false), '/home');
      });
    }
  });

  group('Web', () {
    group('direcciones de las pestañas móviles (RF-29)', () {
      for (final session in _Session.values) {
        test('/home → / (${session.name})', () {
          expect(_redirect('/home', isWeb: true, session: session), '/');
        });

        test('/services → landing en precios (${session.name})', () {
          expect(
            _redirect('/services', isWeb: true, session: session),
            '/?section=prices',
          );
        });
      }
    });

    group('páginas legales: públicas (spec 013, RF-15)', () {
      for (final session in _Session.values) {
        for (final path in [
          '/privacy',
          '/privacy?lang=pt',
          '/delete-account',
          '/delete-account?lang=es',
        ]) {
          test('$path sin redirección (${session.name})', () {
            expect(_redirect(path, isWeb: true, session: session), isNull);
          });
        }
      }
    });

    group('detalle de un servicio o combo: público (spec 004, RF-43)', () {
      for (final session in _Session.values) {
        for (final path in [
          '/services/service/spa',
          '/services/combo/full-gel',
          '/services/service/no-existe',
        ]) {
          test('$path sin redirección (${session.name})', () {
            expect(_redirect(path, isWeb: true, session: session), isNull);
          });
        }
      }
    });

    group('sin sesión', () {
      for (final path in [
        '/booking',
        '/profile',
        '/admin',
        '/admin/users',
        '/admin/settings',
      ]) {
        test('$path pide iniciar sesión y vuelve después (RF-19, RF-29)', () {
          final redirect = _redirect(path, isWeb: true);

          expect(Uri.parse(redirect!).path, '/login');
          expect(Uri.parse(redirect).queryParameters['next'], path);
        });
      }

      for (final path in ['/', '/login', '/capture_phone']) {
        test('$path se muestra sin redirigir', () {
          expect(_redirect(path, isWeb: true), isNull);
        });
      }
    });

    test('con la ficha cargando no se redirige', () {
      for (final path in ['/', '/login', '/booking', '/admin']) {
        expect(
          _redirect(path, isWeb: true, session: _Session.loading),
          isNull,
          reason: path,
        );
      }
    });

    group('sin WhatsApp', () {
      test('la landing se ve', () {
        expect(_redirect('/', isWeb: true, session: _Session.noPhone), isNull);
      });

      test('la captura se ve', () {
        expect(
          _redirect(
            '/capture_phone?next=/booking',
            isWeb: true,
            session: _Session.noPhone,
          ),
          isNull,
        );
      });

      for (final path in ['/booking', '/profile', '/admin']) {
        test('$path pide el WhatsApp y vuelve después (RF-20)', () {
          final redirect = _redirect(
            path,
            isWeb: true,
            session: _Session.noPhone,
          );

          expect(Uri.parse(redirect!).path, '/capture_phone');
          expect(Uri.parse(redirect).queryParameters['next'], path);
        });
      }

      test('al volver del login, la captura conserva el destino (RF-20)', () {
        final redirect = _redirect(
          '/login?next=/booking',
          isWeb: true,
          session: _Session.noPhone,
        );

        expect(Uri.parse(redirect!).path, '/capture_phone');
        expect(Uri.parse(redirect).queryParameters['next'], '/booking');
      });

      test('"Entrar" sin destino pide el WhatsApp y vuelve a la landing', () {
        final redirect = _redirect(
          '/login',
          isWeb: true,
          session: _Session.noPhone,
        );

        expect(Uri.parse(redirect!).path, '/capture_phone');
        expect(Uri.parse(redirect).queryParameters['next'], '/');
      });
    });

    group('con sesión completa', () {
      test('el login lleva al destino pedido (RF-20)', () {
        expect(
          _redirect(
            '/login?next=/booking',
            isWeb: true,
            session: _Session.client,
          ),
          '/booking',
        );
      });

      test('la captura lleva al destino pedido (RF-20)', () {
        expect(
          _redirect(
            '/capture_phone?next=/booking',
            isWeb: true,
            session: _Session.client,
          ),
          '/booking',
        );
      });

      test('"Entrar" sin destino vuelve a la landing (RF-24)', () {
        expect(_redirect('/login', isWeb: true, session: _Session.client), '/');
      });

      for (final path in ['/', '/booking', '/profile']) {
        test('$path se muestra (RF-21)', () {
          expect(
            _redirect(path, isWeb: true, session: _Session.client),
            isNull,
          );
        });
      }

      for (final path in ['/admin', '/admin/users', '/admin/settings']) {
        test('una clienta en $path va a la landing', () {
          expect(_redirect(path, isWeb: true, session: _Session.client), '/');
        });

        test('la admin ve $path', () {
          expect(_redirect(path, isWeb: true, session: _Session.admin), isNull);
        });
      }
    });
  });

  group('safeNext en Web (spec 002, D-4)', () {
    for (final next in [
      '/',
      '/booking',
      '/profile',
      '/admin',
      '/admin/users',
      '/admin/settings',
      '/admin/services',
      '/admin/closures',
      '/admin/closures/new',
      '/admin/shop',
      '/admin/shop/new',
      '/admin/shop/p1',
      '/admin/shop/p1/edit',
      '/admin/shop/0b8e-4f1a_X',
      '/admin/shop/invoices',
      '/admin/shop/invoices/new',
      '/admin/shop/invoices/inv-1',
      '/admin/shop/invoices/0b8e-4f1a_X',
      '/admin/appointments/t1/edit',
      // Abierta desde los turnos que chocan con un cierre (Navegación).
      '/admin/closures/new/appointments/t1/edit',
    ]) {
      test('$next se acepta', () => expect(safeNext(next, isWeb: true), next));
    }

    // La edición de un turno (spec 008): solo con un id válido.
    for (final next in [
      '/admin/appointments//edit',
      '/admin/appointments/t1',
      '/admin/appointments/a.b/edit',
      '/admin/appointments/t1/edit?x=1',
      '/admin/appointments/t1/edit/more',
      '/admin/closures/appointments/t1/edit',
      '/admin/closures/new/appointments/t1',
      '/admin/shop/',
      '/admin/shop/a.b',
      '/admin/shop/p1/delete',
      '/admin/shop/p1/edit/more',
      '/admin/shop/p1?x=1',
      '/admin/shop/invoices/',
      '/admin/shop/invoices/a.b',
      '/admin/shop/invoices/inv-1/edit',
      '/admin/shop/invoices/inv-1?x=1',
    ]) {
      test('$next se cambia por /', () {
        expect(safeNext(next, isWeb: true), '/');
      });
    }

    for (final next in [
      null,
      '',
      'https://x.com',
      '//x.com',
      '/nada',
      'booking',
      '/login',
      '/capture_phone',
    ]) {
      test('${next ?? 'null'} se cambia por /', () {
        expect(safeNext(next, isWeb: true), '/');
      });
    }

    test('un destino externo no sale de la web tras el login', () {
      expect(
        _redirect(
          '/login?next=https://x.com',
          isWeb: true,
          session: _Session.client,
        ),
        '/',
      );
    });
  });

  group('reservar un servicio desde su detalle (spec 005, RF-40 a RF-42)', () {
    for (final isWeb in [true, false]) {
      final platform = isWeb ? 'Web' : 'móvil';

      for (final next in [
        '/booking?service=gel-short',
        '/booking?combo=full_gel-2',
      ]) {
        test('$platform: safeNext conserva $next', () {
          expect(safeNext(next, isWeb: isWeb), next);
        });
      }

      for (final next in [
        '/booking?service=',
        '/booking?service=a%20b',
        '/booking?service=${'x' * 65}',
        '/booking?other=x',
        '/booking?service=a&combo=b',
        '/booking?service=a&service=b',
        '/booking?service=a&utm=x',
      ]) {
        test('$platform: safeNext cambia $next por /booking', () {
          expect(safeNext(next, isWeb: isWeb), '/booking');
        });
      }

      test('$platform: safeNext no deja salir con /booking?…', () {
        final home = isWeb ? '/' : '/home';
        expect(safeNext('/bookingx?service=a', isWeb: isWeb), home);
        expect(safeNext('https://x.com/booking?service=a', isWeb: isWeb), home);
      });

      test('$platform: sin WhatsApp, la captura conserva el servicio', () {
        final redirect = _redirect(
          '/booking?service=gel-short',
          isWeb: isWeb,
          session: _Session.noPhone,
        );
        expect(Uri.parse(redirect!).path, '/capture_phone');
        expect(
          Uri.parse(redirect).queryParameters['next'],
          '/booking?service=gel-short',
        );
      });

      test('$platform: tras la captura vuelve al servicio', () {
        expect(
          _redirect(
            '/capture_phone?next=${Uri.encodeQueryComponent('/booking?combo=c1')}',
            isWeb: isWeb,
            session: _Session.client,
          ),
          '/booking?combo=c1',
        );
      });
    }

    test('Web: sin sesión, el login conserva el servicio (RF-41)', () {
      final redirect = _redirect('/booking?service=gel-short', isWeb: true);
      expect(Uri.parse(redirect!).path, '/login');
      expect(
        Uri.parse(redirect).queryParameters['next'],
        '/booking?service=gel-short',
      );
    });

    test('Web: con un id no válido, el login vuelve a /booking', () {
      final redirect = _redirect('/booking?service=a%20b', isWeb: true);
      expect(Uri.parse(redirect!).queryParameters['next'], '/booking');
    });

    test('Web: otras páginas no llevan su query al login', () {
      final redirect = _redirect('/profile?x=1', isWeb: true);
      expect(Uri.parse(redirect!).queryParameters['next'], '/profile');
    });
  });
}
