import 'package:cupertino_ui/cupertino_ui.dart'
    show GlobalCupertinoLocalizations;
import 'package:flutter_localizations/flutter_localizations.dart'
    show GlobalWidgetsLocalizations;
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shaddai/core/widgets/legacy_material_bridge.dart';
import 'package:table_calendar/table_calendar.dart';

/// El puente del calendario (spec 019, plan D-5): las flechas de mes de
/// `table_calendar` son un `InkWell` del Material antiguo y necesitan un
/// `Material` antiguo encima, que la app en `material_ui` no tiene.
void main() {
  const monthTitles = {
    'es': ('noviembre de 2026', 'diciembre de 2026'),
    'pt': ('novembro de 2026', 'dezembro de 2026'),
  };

  for (final brightness in Brightness.values) {
    for (final MapEntry(key: language, value: titles) in monthTitles.entries) {
      testWidgets(
        'las flechas cambian de mes (${brightness.name}, $language)',
        (tester) async {
          final (november, december) = titles;
          await tester.pumpWidget(
            MaterialApp(
              theme: ThemeData(brightness: brightness),
              locale: Locale(language),
              supportedLocales: const [Locale('es'), Locale('pt')],
              localizationsDelegates: const [
                GlobalMaterialLocalizations.delegate,
                GlobalWidgetsLocalizations.delegate,
                GlobalCupertinoLocalizations.delegate,
              ],
              home: Scaffold(
                body: LegacyMaterialBridge(
                  child: TableCalendar<void>(
                    locale: language,
                    firstDay: DateTime(2026, 11, 1),
                    lastDay: DateTime(2026, 12, 31),
                    focusedDay: DateTime(2026, 11, 10),
                    availableCalendarFormats: const {CalendarFormat.month: ''},
                  ),
                ),
              ),
            ),
          );
          await tester.pumpAndSettle();
          expect(tester.takeException(), isNull);
          expect(find.text(november), findsOneWidget);

          await tester.tap(find.byIcon(Icons.chevron_right));
          await tester.pumpAndSettle();
          expect(tester.takeException(), isNull);
          expect(find.text(december), findsOneWidget);

          await tester.tap(find.byIcon(Icons.chevron_left));
          await tester.pumpAndSettle();
          expect(tester.takeException(), isNull);
          expect(find.text(november), findsOneWidget);
        },
      );
    }
  }
}
