import 'dart:ui';

import 'package:flutter_test/flutter_test.dart';
import 'package:shaddai/l10n/app_localizations.dart';

/// Textos del menú del panel y del aviso de cambios sin guardar (spec 020,
/// plan § 6, RNF-1).
void main() {
  List<String> texts(AppLocalizations l10n) => [
    l10n.adminMenuLabel,
    l10n.adminMenuAgenda,
    l10n.adminMenuClients,
    l10n.adminMenuServices,
    l10n.adminMenuClosures,
    l10n.adminMenuShop,
    l10n.adminMenuSchedule,
    l10n.adminMenuBackToSite,
    l10n.adminMenuBackToApp,
    l10n.adminUnsavedTitle,
    l10n.adminUnsavedBody,
    l10n.adminUnsavedKeep,
    l10n.adminUnsavedDiscard,
  ];

  test('en español', () {
    expect(texts(lookupAppLocalizations(const Locale('es'))), [
      'Menú del panel',
      'Agenda',
      'Clientes',
      'Servicios',
      'Cierres',
      'Tienda',
      'Horarios',
      'Volver al sitio',
      'Volver a la app',
      'Tienes cambios sin guardar',
      'Si sales ahora, se pierde lo que cambiaste.',
      'Seguir editando',
      'Salir sin guardar',
    ]);
  });

  test('en portugués', () {
    expect(texts(lookupAppLocalizations(const Locale('pt'))), [
      'Menu do painel',
      'Agenda',
      'Clientes',
      'Serviços',
      'Fechamentos',
      'Loja',
      'Horários',
      'Voltar ao site',
      'Voltar ao app',
      'Você tem alterações não salvas',
      'Se sair agora, você perde o que alterou.',
      'Continuar editando',
      'Sair sem salvar',
    ]);
  });
}
