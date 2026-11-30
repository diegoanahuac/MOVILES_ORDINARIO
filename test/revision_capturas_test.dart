import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:huellas/core/dependencias.dart';
import 'package:huellas/core/errors/app_exception.dart';
import 'package:huellas/core/routes/app_routes.dart';
import 'package:huellas/presentation/screens/ajustes_screen.dart';
import 'package:huellas/presentation/screens/detalle_entrada_screen.dart';
import 'package:huellas/presentation/screens/explorar_screen.dart';
import 'package:huellas/presentation/screens/mapa_entradas_screen.dart';
import 'package:huellas/presentation/screens/nueva_entrada_screen.dart';
import 'package:huellas/services/api_service.dart';
import 'package:huellas/services/sync_service.dart';
import 'package:intl/date_symbol_data_local.dart';

import 'helpers/dobles.dart';

/// Pruebas que salieron de la revisión de las capturas del recorrido en el
/// simulador (docs/capturas_v2). Cada una cubre un hallazgo ya corregido.

const _sinConexion =
    ServidorException('No hay conexión con el servidor. Revisa tu Wi-Fi y la URL en Ajustes.');

/// Tamaño de la pantalla del iPhone 17 Pro en puntos.
const _iPhone = Size(402, 874);

/// App mínima como la real: AppScope, textos en español y rutas con nombre.
Widget _app(Dependencias deps, {Widget? home, String? rutaInicial}) => AppScope(
      dependencias: deps,
      child: MaterialApp(
        locale: const Locale('es', 'MX'),
        supportedLocales: const [Locale('es', 'MX')],
        localizationsDelegates: GlobalMaterialLocalizations.delegates,
        navigatorObservers: [AppRoutes.observador],
        onGenerateRoute: AppRoutes.generar,
        home: home,
        onGenerateInitialRoutes: home != null
            ? null
            : (_) => [AppRoutes.generar(RouteSettings(name: rutaInicial))],
      ),
    );

Future<void> _pantallaDeIPhone(WidgetTester t) async {
  await t.binding.setSurfaceSize(_iPhone);
  addTearDown(() => t.binding.setSurfaceSize(null));
}

void main() {
  setUpAll(() => initializeDateFormatting('es_MX'));

  group('detalle de la entrada', () {
    testWidgets('el título sobre la foto usa dos renglones abierto y uno contraído',
        (t) async {
      await _pantallaDeIPhone(t);
      final diario = DiarioEnMemoria();
      // Texto largo para que se pueda desplazar hasta contraer la barra.
      final guardada = await diario.guardar(
          entradaDePrueba(titulo: 'Cenote Zací en Valladolid', foto: 'x.jpg')
              .copyWith(contenido: 'Nadamos en el cenote. ' * 80));
      await t.pumpWidget(_app(
        dependenciasDePrueba(diario: diario),
        home: DetalleEntradaScreen(id: guardada.id!),
      ));
      await t.pumpAndSettle();

      Text titulo() => t.widget<Text>(find.descendant(
          of: find.byType(FlexibleSpaceBar), matching: find.text('Cenote Zací en Valladolid')));
      expect(titulo().maxLines, 2); // Antes: 1, y se veía "Cenote Zací en Va…".

      await t.drag(find.byType(CustomScrollView), const Offset(0, -600));
      await t.pumpAndSettle();
      expect(titulo().maxLines, 1);
      expect(t.takeException(), isNull);
    });
  });

  group('lista de entradas', () {
    testWidgets('los filtros dicen "Ánimo: todos" y "Álbum: todos", y muestran lo elegido',
        (t) async {
      await _pantallaDeIPhone(t);
      final albumes = AlbumesEnMemoria();
      await albumes.crear('Viaje a Valladolid');
      final diario = DiarioEnMemoria();
      await diario.guardar(entradaDePrueba(titulo: 'Cenote', albumId: 1));
      await t.pumpWidget(_app(dependenciasDePrueba(diario: diario, albumes: albumes),
          rutaInicial: AppRoutes.lista));
      await t.pumpAndSettle();

      // Antes: "Todos los án…" y "Todos los ál…" (no cabían).
      expect(find.text('Ánimo: todos'), findsOneWidget);
      expect(find.text('Álbum: todos'), findsOneWidget);

      await t.tap(find.text('Álbum: todos'));
      await t.pumpAndSettle();
      expect(find.text('Todos'), findsWidgets); // La opción "sin filtro" del menú.
      await t.tap(find.text('Viaje a Valladolid').last);
      await t.pumpAndSettle();

      expect(find.text('Álbum: todos'), findsNothing);
      expect(find.text('Viaje a Valladolid'), findsWidgets);
      expect(find.text('Cenote'), findsOneWidget);
    });

    testWidgets('un título largo usa dos renglones y la calificación baja al renglón de la fecha',
        (t) async {
      await _pantallaDeIPhone(t);
      final diario = DiarioEnMemoria();
      await diario.guardar(entradaDePrueba(titulo: 'Zona arqueológica de Ek Balam'));
      await t.pumpWidget(_app(dependenciasDePrueba(diario: diario), rutaInicial: AppRoutes.lista));
      await t.pumpAndSettle();

      final titulo = t.widget<Text>(find.text('Zona arqueológica de Ek Balam'));
      expect(titulo.maxLines, 2);
      // La estrella comparte renglón con la fecha, no con el título.
      final renglonFecha = find.ancestor(
          of: find.textContaining('de nov ·'), matching: find.byType(Row));
      expect(find.descendant(of: renglonFecha.first, matching: find.byIcon(Icons.star_rounded)),
          findsOneWidget);
      expect(t.takeException(), isNull);
    });

    testWidgets('"Reintentar envíos" sin conexión da un aviso corto con el botón Ajustes',
        (t) async {
      await _pantallaDeIPhone(t);
      final diario = DiarioEnMemoria();
      final api = ApiFalsa()..fallarCon = _sinConexion;
      await diario.guardar(entradaDePrueba(titulo: 'Pendiente', compartida: true));
      await t.pumpWidget(_app(
        dependenciasDePrueba(
          diario: diario,
          api: api,
          preferencias: PreferenciasFalsas(aliasGuardado: 'diego', id: 7),
        ),
        rutaInicial: AppRoutes.lista,
      ));
      await t.pumpAndSettle();

      await t.tap(find.byTooltip('Reintentar envíos'));
      await t.pump();
      await t.pump(const Duration(milliseconds: 300));

      // Antes: "No se pudo enviar: No hay conexión con el servidor. Revisa tu
      // Wi-Fi y la URL en Ajustes." más el botón "Ajustes" (4 renglones).
      expect(find.text('No se pudo enviar: sin conexión con el servidor'), findsOneWidget);
      expect(find.widgetWithText(SnackBarAction, 'Ajustes'), findsOneWidget);
    });
  });

  test('ResumenSync dice si el último error fue la falta de conexión', () async {
    final diario = DiarioEnMemoria();
    final api = ApiFalsa()..fallarCon = _sinConexion;
    final sync = SyncServiceApi(diario, api, PreferenciasFalsas(aliasGuardado: 'diego', id: 7),
        BitacoraFalsa(), MediaFalsa());
    await diario.guardar(entradaDePrueba(compartida: true));

    expect((await sync.reintentarPendientes()).sinConexion, isTrue);

    api.fallarCon = const ServidorException('Datos no válidos', codigoHttp: 422);
    final resumen = await sync.reintentarPendientes(incluirErrores: true);
    expect(resumen.fallidas, 1);
    expect(resumen.sinConexion, isFalse);
  });

  group('Ajustes', () {
    test('"Probar conexión" dice en palabras el estado del servidor y la versión de la API', () {
      expect(
        textoSalud(const SaludServidor(estado: 'ok', baseDeDatos: 'ok', version: '1.0')),
        'Servidor: en línea\nBase de datos: conectada\nVersión de la API: 1.0',
      );
      // Si algo falla se muestra lo que respondió el servidor.
      expect(
        textoSalud(const SaludServidor(estado: 'ok', baseDeDatos: 'sin tablas', version: '1.0')),
        contains('Base de datos: sin tablas'),
      );
    });

    testWidgets('el diálogo de "Probar conexión" ya no muestra "ok" crudo', (t) async {
      await t.binding.setSurfaceSize(const Size(800, 1600));
      addTearDown(() => t.binding.setSurfaceSize(null));
      await t.pumpWidget(_app(dependenciasDePrueba(), home: const AjustesScreen()));
      await t.pumpAndSettle();

      await t.tap(find.text('Probar conexión'));
      await t.pumpAndSettle();

      expect(find.text('Conexión correcta'), findsOneWidget);
      expect(find.textContaining('Servidor: en línea'), findsOneWidget);
      expect(find.textContaining('Versión de la API: 1.0'), findsOneWidget);
      expect(find.textContaining(': ok'), findsNothing);
    });

    testWidgets('la ayuda de la URL va en dos renglones completos', (t) async {
      await _pantallaDeIPhone(t);
      await t.pumpWidget(_app(dependenciasDePrueba(), home: const AjustesScreen()));
      await t.pumpAndSettle();

      expect(
        find.text('Simulador: http://127.0.0.1:8000\niPhone: http://<IP de tu Mac>:8000'),
        findsOneWidget,
      );
    });
  });

  group('formulario', () {
    testWidgets('con el diálogo "Nuevo álbum" abierto, el selector conserva el álbum anterior',
        (t) async {
      await t.binding.setSurfaceSize(const Size(800, 2200));
      addTearDown(() => t.binding.setSurfaceSize(null));
      await t.pumpWidget(_app(dependenciasDePrueba(), home: const NuevaEntradaScreen()));
      await t.pumpAndSettle();

      FormFieldState<int?> selector() =>
          t.state<FormFieldState<int?>>(find.byType(DropdownButtonFormField<int?>));
      await t.tap(find.text('Sin álbum'));
      await t.pumpAndSettle();
      await t.tap(find.text('Nuevo álbum…').last);
      await t.pumpAndSettle();

      expect(find.text('Nuevo álbum'), findsOneWidget); // El diálogo está abierto.
      expect(selector().value, isNull); // Antes: -1 ("+ Nuevo álbum…" detrás del diálogo).

      await t.tap(find.text('Cancelar'));
      await t.pumpAndSettle();
      expect(selector().value, isNull);
    });

    testWidgets('después de guardar con errores, el aviso se quita al corregir el campo',
        (t) async {
      await t.binding.setSurfaceSize(const Size(800, 2200));
      addTearDown(() => t.binding.setSurfaceSize(null));
      await t.pumpWidget(_app(dependenciasDePrueba(), home: const NuevaEntradaScreen()));
      await t.pumpAndSettle();

      await t.tap(find.text('Guardar'));
      await t.pumpAndSettle();
      expect(find.text('Ponle un título'), findsOneWidget);
      expect(find.text('Escribe o dicta algo'), findsOneWidget);

      await t.enterText(find.widgetWithText(TextFormField, 'Título del día'), 'Cenote Zací');
      await t.pumpAndSettle();

      // Antes el aviso seguía ahí hasta volver a tocar Guardar.
      expect(find.text('Ponle un título'), findsNothing);
      expect(find.text('Escribe o dicta algo'), findsOneWidget);
    });
  });

  testWidgets('formulario: una etiqueta agregada tras otro cambio no deja el aviso pegado',
      (t) async {
    // Antes: reset() regresaba el campo al texto que tenía cuando el
    // formulario se reconstruyó (aquí, al elegir el ánimo) y al guardar salía
    // otra vez "Toca + para agregar…" aunque la etiqueta ya estaba agregada.
    await t.binding.setSurfaceSize(const Size(800, 2200));
    addTearDown(() => t.binding.setSurfaceSize(null));
    final etiquetas = EtiquetasEnMemoria();
    final diario = DiarioEnMemoria(etiquetas);
    await t.pumpWidget(_app(dependenciasDePrueba(diario: diario, etiquetas: etiquetas),
        home: const NuevaEntradaScreen()));
    await t.pumpAndSettle();

    await t.enterText(find.widgetWithText(TextFormField, 'Título del día'), 'Laguna');
    await t.enterText(find.widgetWithText(TextFormField, '¿Qué pasó hoy?'), 'Siete colores.');
    await t.enterText(find.widgetWithText(TextFormField, 'Agregar etiqueta'), 'viaje');
    await t.tap(find.text('😄 Feliz')); // El formulario se reconstruye.
    await t.pumpAndSettle();
    await t.tap(find.byTooltip('Agregar etiqueta'));
    await t.pumpAndSettle();
    await t.tap(find.text('Guardar'));
    await t.pumpAndSettle();

    expect(find.textContaining('Toca + para agregar'), findsNothing);
    expect(diario.entradas.single.etiquetas.map((e) => e.nombre), ['viaje']);
  });

  group('Explorar', () {
    testWidgets('la foto se ve completa (4:3) y el título usa hasta dos renglones', (t) async {
      await _pantallaDeIPhone(t);
      final api = ApiFalsa()
        ..huellasServidor.add(huellaDePrueba(titulo: 'Atardecer en el malecón de Progreso'));
      await t.pumpWidget(_app(dependenciasDePrueba(api: api), home: const ExplorarScreen()));
      await t.pumpAndSettle();

      final foto = t.widget<AspectRatio>(find.byType(AspectRatio).first);
      expect(foto.aspectRatio, closeTo(4 / 3, 0.001));
      expect(t.widget<Text>(find.text('Atardecer en el malecón de Progreso')).maxLines, 2);
      expect(t.takeException(), isNull);
    });

    test('la cuadrícula tiene 2 columnas en el iPhone y más en el iPad', () {
      final iPhone = delegadoCuadriculaHuellas(378, TextScaler.noScaling)
          as SliverGridDelegateWithFixedCrossAxisCount;
      expect(iPhone.crossAxisCount, 2);
      // Celda de 183 px: foto de 137 px de alto (4:3) más el texto.
      expect(iPhone.mainAxisExtent, greaterThan(183 * 3 / 4 + 80));

      final iPad = delegadoCuadriculaHuellas(1000, TextScaler.noScaling)
          as SliverGridDelegateWithFixedCrossAxisCount;
      expect(iPad.crossAxisCount, 5);

      // Con letra más grande la celda crece (el texto no se corta).
      final letraGrande = delegadoCuadriculaHuellas(378, const TextScaler.linear(1.5))
          as SliverGridDelegateWithFixedCrossAxisCount;
      expect(letraGrande.mainAxisExtent, greaterThan(iPhone.mainAxisExtent!));
    });
  });

  testWidgets('el mapa de recuerdos dice cuántos recuerdos hay', (t) async {
    await t.pumpWidget(const MaterialApp(
      home: Scaffold(body: Column(children: [ResumenMapa(recuerdos: 7), ResumenMapa(recuerdos: 1)])),
    ));

    expect(find.text('7 recuerdos en el mapa'), findsOneWidget);
    expect(find.text('1 recuerdo en el mapa'), findsOneWidget);
  });
}
