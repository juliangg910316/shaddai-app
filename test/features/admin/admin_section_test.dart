import 'package:flutter_test/flutter_test.dart';
import 'package:shaddai/features/admin/logic/admin_section.dart';

/// Lógica pura de las secciones del panel (spec 020, plan § 3, T1). Las pilas
/// van de abajo arriba.
void main() {
  test('las seis secciones, en su orden y con su dirección (RF-3, RF-5)', () {
    expect(
      [for (final section in AdminSection.values) (section.name, section.path)],
      [
        ('agenda', '/admin'),
        ('clients', '/admin/users'),
        ('services', '/admin/services'),
        ('closures', '/admin/closures'),
        ('shop', '/admin/shop'),
        ('schedule', '/admin/settings'),
      ],
    );
  });

  group('ir a una sección en el móvil (RF-5)', () {
    final cases =
        <
          ({
            String name,
            List<String> stack,
            AdminSection target,
            int pops,
            bool replace,
            String? push,
          })
        >[
          (
            name: 'de la agenda a otra sección',
            stack: ['/profile', '/admin'],
            target: AdminSection.clients,
            pops: 0,
            replace: false,
            push: '/admin/users',
          ),
          (
            name: 'de una sección a otra deja la agenda debajo',
            stack: ['/profile', '/admin', '/admin/users'],
            target: AdminSection.shop,
            pops: 1,
            replace: false,
            push: '/admin/shop',
          ),
          (
            name: 'a la agenda desde un detalle',
            stack: ['/profile', '/admin', '/admin/shop', '/admin/shop/p1'],
            target: AdminSection.agenda,
            pops: 2,
            replace: false,
            push: null,
          ),
          (
            name: 'a la página principal desde su formulario',
            stack: ['/admin', '/admin/services', '/admin/services/combo/c1'],
            target: AdminSection.services,
            pops: 1,
            replace: false,
            push: null,
          ),
          (
            name: 'sin agenda en la pila',
            stack: ['/profile', '/admin/users'],
            target: AdminSection.shop,
            pops: 0,
            replace: true,
            push: '/admin/shop',
          ),
          (
            name: 'a la agenda sin agenda en la pila',
            stack: ['/admin/users'],
            target: AdminSection.agenda,
            pops: 0,
            replace: true,
            push: null,
          ),
        ];
    for (final c in cases) {
      test(c.name, () {
        expect(adminSectionMove(c.stack, c.target), (
          pops: c.pops,
          replace: c.replace,
          push: c.push,
        ));
      });
    }
  });

  test('salir del panel en el móvil (RF-8)', () {
    const cases = <(List<String>, int?)>[
      (['/profile', '/admin'], 1),
      (['/home', '/admin', '/admin/shop', '/admin/shop/p1'], 3),
      (['/profile', '/admin/users'], 1),
      // Sin nada debajo del panel.
      (['/admin'], null),
      (['/admin', '/admin/users'], null),
      // Una dirección que solo empieza igual no es del panel.
      (['/administration', '/admin'], 1),
    ];
    for (final (stack, pops) in cases) {
      expect(adminExitPops(stack), pops, reason: '$stack');
    }
  });
}
