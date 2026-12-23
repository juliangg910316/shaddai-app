import 'package:flutter_test/flutter_test.dart';
import 'package:shaddai/features/admin/presentation/admin_dashboard_view.dart';
import 'package:shaddai/features/admin/presentation/admin_users_view.dart';

import '../../helpers/pump_web_app.dart';

/// Las páginas cambian sin animación (spec 019, plan D-7). Con la app en
/// `material_ui`, `go_router` la reconoce como `MaterialApp` y animaría cada
/// página; antes de la migración no lo hacía, y nada visible cambia (RF-8).
void main() {
  for (final (platform, isWeb) in [('Android', false), ('Web', true)]) {
    testWidgets('al abrir una página y al volver, la otra desaparece en el '
        'primer fotograma, en $platform', (tester) async {
      final pump = isWeb ? pumpWebApp : pumpMobileApp;
      await pump(tester, location: '/admin', user: testAdmin);
      expect(find.byType(AdminDashboardView), findsOneWidget);

      webRouter(tester).push('/admin/users');
      await tester.pump();
      await tester.pump();
      expect(find.byType(AdminUsersView), findsOneWidget);
      expect(find.byType(AdminDashboardView), findsNothing);

      webRouter(tester).pop();
      await tester.pump();
      await tester.pump();
      expect(find.byType(AdminDashboardView), findsOneWidget);
      expect(find.byType(AdminUsersView), findsNothing);
      await settleWeb(tester);
    });
  }
}
