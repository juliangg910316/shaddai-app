import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';

/// La web publicada en dshaddai.com (spec 013, RF-1, RF-2, RF-4, RF-5,
/// RF-12; plan § 2, D-3, D-8). Fija lo que tienen los archivos de `web/`;
/// lo que hace Hostinger con ellos se comprueba en `release-check.md`.
void main() {
  String read(String path) => File(path).readAsStringSync();

  group('.htaccess de Hostinger', () {
    late String htaccess;
    setUp(() => htaccess = read('web/.htaccess'));

    test('fuerza HTTPS (RF-1)', () {
      expect(htaccess, contains('RewriteEngine On'));
      expect(htaccess, contains('RewriteCond %{HTTPS} !=on'));
      expect(
        htaccess,
        contains('https://dshaddai.com%{REQUEST_URI} [L,R=301]'),
      );
    });

    test('lleva www a dshaddai.com con 301 (RF-1)', () {
      expect(
        htaccess,
        contains(r'RewriteCond %{HTTP_HOST} ^www\.dshaddai\.com$ [NC]'),
      );
    });

    test('lo que no es un archivo sirve index.html, para recargar cualquier '
        'página (RF-2)', () {
      expect(htaccess, contains('RewriteCond %{REQUEST_FILENAME} !-f'));
      expect(htaccess, contains('RewriteCond %{REQUEST_FILENAME} !-d'));
      expect(htaccess, contains('RewriteRule ^ index.html [L]'));
    });

    // Los archivos de Flutter sin huella en el nombre: si el navegador los
    // guarda (Hostinger pone una semana a los .js), una versión nueva
    // cargaría index.html nuevo con el código viejo. Con no-cache el
    // navegador los guarda, pero pregunta si cambiaron (304 si no).
    test('los archivos de la app sin huella en el nombre no se guardan en '
        'caché: siempre la última versión (RF-12)', () {
      final match = RegExp(r'<FilesMatch "\^\((.+)\)\$">').firstMatch(htaccess);
      expect(match, isNotNull);
      final files = match!.group(1)!.replaceAll(r'\.', '.').split('|');
      expect(
        files,
        containsAll([
          'index.html',
          'flutter_bootstrap.js',
          'version.json',
          'main.dart.js',
          'flutter.js',
          'flutter_service_worker.js',
          'manifest.json',
          'AssetManifest.bin',
          'AssetManifest.bin.json',
          'FontManifest.json',
        ]),
      );
      expect(htaccess, contains('Header set Cache-Control "no-cache"'));
    });
  });

  group('index.html', () {
    late String html;
    setUp(() => html = read('web/index.html'));

    test('en portugués de Brasil, con título y descripción (RF-5)', () {
      expect(html, contains('<html lang="pt-BR">'));
      // El mismo título que pone Flutter (`webAppTitle`), para que la
      // pestaña no cambie al terminar de cargar (spec 002).
      expect(html, contains('<title>Studio Shaddai · Nail Designer</title>'));
      expect(html, contains('<meta name="description" content="Manicure,'));
    });

    test('vista previa al compartir: Open Graph y Twitter (RF-5)', () {
      for (final tag in [
        '<meta property="og:type" content="website">',
        '<meta property="og:site_name" content="Studio Shaddai">',
        '<meta property="og:title" content="Studio Shaddai · Nail Designer em '
            'Curitiba">',
        '<meta property="og:description" content="',
        '<meta property="og:image" content="https://dshaddai.com/og-image.png">',
        '<meta property="og:image:width" content="1200">',
        '<meta property="og:image:height" content="630">',
        '<meta property="og:url" content="https://dshaddai.com/">',
        '<meta property="og:locale" content="pt_BR">',
        '<meta property="og:locale:alternate" content="es_ES">',
        '<meta name="twitter:card" content="summary_large_image">',
      ]) {
        expect(html, contains(tag), reason: tag);
      }
    });

    test('el nombre al añadirla a la pantalla de inicio y el color de la '
        'marca (RF-5)', () {
      expect(
        html,
        contains(
          '<meta name="apple-mobile-web-app-title" content="Studio Shaddai">',
        ),
      );
      expect(html, contains('<meta name="theme-color" content="#F5F1E8">'));
    });

    test('la clave de Maps para Web ya no es el marcador (RF-4, D-8)', () {
      expect(html, isNot(contains('REPLACE_WITH_WEB_MAPS_API_KEY')));
      expect(
        html,
        matches(
          RegExp(r'maps\.googleapis\.com/maps/api/js\?key=AIza[\w-]{35}'),
        ),
      );
    });
  });

  test('manifest.json con el nombre y los colores de la marca (RF-5)', () {
    final manifest =
        jsonDecode(read('web/manifest.json')) as Map<String, Object?>;
    expect(manifest['name'], 'Studio Shaddai');
    expect(manifest['short_name'], 'Studio Shaddai');
    expect(manifest['description'], isNot(contains('Flutter')));
    expect(manifest['lang'], 'pt-BR');
    expect(manifest['background_color'], '#F5F1E8');
    expect(manifest['theme_color'], '#2E3D28');
  });

  test('og-image.png existe y mide 1200×630 (RF-5)', () {
    final bytes = File('web/og-image.png').readAsBytesSync();
    // Firma PNG y cabecera IHDR: ancho y alto en los bytes 16 a 23.
    expect(bytes.sublist(1, 4), 'PNG'.codeUnits);
    final header = ByteData.sublistView(bytes, 16, 24);
    expect(header.getUint32(0), 1200);
    expect(header.getUint32(4), 630);
  });

  test('las direcciones van sin # (RF-2, D-3)', () {
    final main = read('lib/main.dart');
    expect(
      main,
      contains("import 'package:flutter_web_plugins/url_strategy.dart';"),
    );
    expect(main, contains('usePathUrlStrategy();'));
  });
}
