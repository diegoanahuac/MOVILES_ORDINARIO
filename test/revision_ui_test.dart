import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:huellas/core/dependencias.dart';
import 'package:huellas/core/errors/app_exception.dart';
import 'package:huellas/core/routes/app_routes.dart';
import 'package:huellas/domain/models/album.dart';
import 'package:huellas/domain/models/entrada_diario.dart';
import 'package:huellas/presentation/screens/detalle_entrada_screen.dart';
import 'package:huellas/presentation/screens/nueva_entrada_screen.dart';
import 'package:intl/date_symbol_data_local.dart';

import 'helpers/dobles.dart';

/// Pruebas que salieron de la revisión de la capa de presentación. Cada una
/// reproduce un hallazgo que ya se corrigió (pruebas de regresión).

/// Álbumes que fallan la primera vez que se consultan y después funcionan.
class AlbumesQueFallanUnaVez extends AlbumesEnMemoria {
  bool _yaFallo = false;

  @override
  Future<List<Album>> obtenerTodos() async {
    if (!_yaFallo) {
      _yaFallo = true;
      throw const AppException('No se pudieron leer tus álbumes.');
    }
    return super.obtenerTodos();
  }
}

/// Diario que falla en obtenerTodas cuando se le pide. Con [demora] el error
/// llega después del siguiente cuadro (como SQLite real por el canal nativo).
class DiarioQueFalla extends DiarioEnMemoria {
  DiarioQueFalla({this.demora});

  final Duration? demora;
  bool fallar = false;

  @override
  Future<List<EntradaDiario>> obtenerTodas({EstadoAnimo? animo, int? albumId}) async {
    if (fallar) {
      if (demora != null) await Future<void>.delayed(demora!);
      throw const AppException('No se pudieron leer tus entradas.');
    }
    return super.obtenerTodas(animo: animo, albumId: albumId);
  }
}

/// App mínima como la real: AppScope, textos en español, rutas con nombre y
/// el observador de rutas.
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

Finder _opcionAnimo(EstadoAnimo a) => find.text('${a.emoji} ${a.etiqueta}').last;

void main() {
  setUpAll(() => initializeDateFormatting('es_MX'));

  testWidgets(
    'formulario: "Reintentar" de álbumes vuelve a cargar y muestra el selector',
    // Antes: setState(() => _cargaAlbumes = ...) devolvía un Future y fallaba.
    (t) async {
      await t.binding.setSurfaceSize(const Size(800, 2200));
      addTearDown(() => t.binding.setSurfaceSize(null));
      await t.pumpWidget(_app(
        dependenciasDePrueba(albumes: AlbumesQueFallanUnaVez()),
        home: const NuevaEntradaScreen(),
      ));
      await t.pumpAndSettle();
      expect(find.text('No se pudieron leer tus álbumes.'), findsOneWidget);

      await t.tap(find.widgetWithText(TextButton, 'Reintentar'));
      await t.pumpAndSettle();

      expect(t.takeException(), isNull);
      expect(find.text('Sin álbum'), findsOneWidget);
    },
  );

  testWidgets(
    'lista: con filtro de álbum, si la recarga falla se ve el error (sin romper la barra)',
    // Antes: la barra recibía una lista de álbumes vacía con el filtro puesto.
    (t) async {
      final diario = DiarioQueFalla(demora: const Duration(milliseconds: 100));
      final albumes = AlbumesEnMemoria();
      await albumes.crear('Viaje a Bacalar');
      await diario.guardar(entradaDePrueba(titulo: 'Laguna', albumId: 1));
      await t.pumpWidget(_app(
        dependenciasDePrueba(diario: diario, albumes: albumes),
        rutaInicial: AppRoutes.lista,
      ));
      await t.pumpAndSettle();

      await t.tap(find.text('Todos los álbumes'));
      await t.pumpAndSettle();
      await t.tap(find.text('Viaje a Bacalar').last);
      await t.pumpAndSettle();

      diario.fallar = true;
      await t.tap(find.text('Todos los ánimos'));
      await t.pumpAndSettle();
      await t.tap(_opcionAnimo(EstadoAnimo.feliz));
      // Un cuadro sin avanzar el reloj: el FutureBuilder se suscribe antes de
      // que llegue el error.
      await t.pump();
      await t.pump(const Duration(milliseconds: 200));

      expect(t.takeException(), isNull);
      expect(find.text('No se pudieron leer tus entradas.'), findsOneWidget);
    },
  );

  testWidgets(
    'lista: si la consulta falla enseguida, el error no queda como Future sin manejar',
    // Antes: _carga = _cargar() dentro de setState sin que nadie esperara el Future.
    (t) async {
      final diario = DiarioQueFalla(); // Falla en microtareas, antes del siguiente cuadro.
      await diario.guardar(entradaDePrueba(titulo: 'Laguna'));
      await t.pumpWidget(_app(dependenciasDePrueba(diario: diario), rutaInicial: AppRoutes.lista));
      await t.pumpAndSettle();

      diario.fallar = true;
      await t.tap(find.text('Todos los ánimos'));
      await t.pumpAndSettle();
      await t.tap(_opcionAnimo(EstadoAnimo.feliz));
      await t.pumpAndSettle();

      expect(find.text('No se pudieron leer tus entradas.'), findsOneWidget);
    },
  );

  testWidgets(
    'formulario: una etiqueta escrita pero sin tocar + no se pierde: se avisa',
    // Antes: el texto del campo se descartaba sin aviso al guardar.
    (t) async {
      await t.binding.setSurfaceSize(const Size(800, 2200));
      addTearDown(() => t.binding.setSurfaceSize(null));
      final etiquetas = EtiquetasEnMemoria();
      final diario = DiarioEnMemoria(etiquetas);
      await t.pumpWidget(_app(
        dependenciasDePrueba(diario: diario, etiquetas: etiquetas),
        home: const NuevaEntradaScreen(),
      ));
      await t.pumpAndSettle();

      await t.enterText(find.widgetWithText(TextFormField, 'Título del día'), 'Laguna');
      await t.enterText(find.widgetWithText(TextFormField, '¿Qué pasó hoy?'), 'Siete colores.');
      await t.enterText(find.widgetWithText(TextFormField, 'Agregar etiqueta'), 'viaje');
      await t.tap(find.text('Guardar')); // Sin tocar el botón + de la etiqueta.
      await t.pumpAndSettle();

      // No se guarda: el campo avisa qué hacer con el texto pendiente.
      expect(diario.entradas, isEmpty);
      expect(find.text('Toca + para agregar "viaje" o borra el texto'), findsOneWidget);

      // Al tocar + se agrega, el aviso desaparece y ya se puede guardar.
      await t.tap(find.byTooltip('Agregar etiqueta'));
      await t.pumpAndSettle();
      expect(find.textContaining('Toca + para agregar'), findsNothing);
      expect(find.text('#viaje'), findsOneWidget);
      await t.tap(find.text('Guardar'));
      await t.pumpAndSettle();

      expect(diario.entradas.single.etiquetas.map((e) => e.nombre), ['viaje']);
    },
  );

  testWidgets('formulario: si se borra el texto pendiente, el aviso se quita y se guarda',
      (t) async {
    await t.binding.setSurfaceSize(const Size(800, 2200));
    addTearDown(() => t.binding.setSurfaceSize(null));
    final etiquetas = EtiquetasEnMemoria();
    final diario = DiarioEnMemoria(etiquetas);
    await t.pumpWidget(_app(
      dependenciasDePrueba(diario: diario, etiquetas: etiquetas),
      home: const NuevaEntradaScreen(),
    ));
    await t.pumpAndSettle();

    await t.enterText(find.widgetWithText(TextFormField, 'Título del día'), 'Laguna');
    await t.enterText(find.widgetWithText(TextFormField, '¿Qué pasó hoy?'), 'Siete colores.');
    final campoEtiqueta = find.widgetWithText(TextFormField, 'Agregar etiqueta');
    await t.enterText(campoEtiqueta, 'viaje');
    await t.tap(find.text('Guardar'));
    await t.pumpAndSettle();
    expect(find.textContaining('Toca + para agregar'), findsOneWidget);

    await t.enterText(campoEtiqueta, '');
    await t.pump();
    expect(find.textContaining('Toca + para agregar'), findsNothing);
    await t.tap(find.text('Guardar'));
    await t.pumpAndSettle();

    expect(diario.entradas.single.etiquetas, isEmpty);
  });

  testWidgets('lista vacía: también se puede deslizar hacia abajo para recargar', (t) async {
    final diario = DiarioEnMemoria();
    await t.pumpWidget(_app(dependenciasDePrueba(diario: diario), rutaInicial: AppRoutes.lista));
    await t.pumpAndSettle();
    expect(find.text('Todavía no escribes nada'), findsOneWidget);

    // Aparece una entrada (por ejemplo, desde otra pantalla) y se desliza.
    await diario.guardar(entradaDePrueba(titulo: 'Cenote Ik Kil'));
    await t.fling(find.text('Todavía no escribes nada'), const Offset(0, 400), 1000);
    await t.pumpAndSettle();

    expect(find.text('Cenote Ik Kil'), findsOneWidget);
  });

  testWidgets('formulario: "Nuevo álbum…" crea el álbum, lo deja elegido y se guarda con él',
      (t) async {
    await t.binding.setSurfaceSize(const Size(800, 2200));
    addTearDown(() => t.binding.setSurfaceSize(null));
    final etiquetas = EtiquetasEnMemoria();
    final diario = DiarioEnMemoria(etiquetas);
    final albumes = AlbumesEnMemoria();
    await t.pumpWidget(_app(
      dependenciasDePrueba(diario: diario, albumes: albumes, etiquetas: etiquetas),
      home: const NuevaEntradaScreen(),
    ));
    await t.pumpAndSettle();

    await t.tap(find.text('Sin álbum'));
    await t.pumpAndSettle();
    await t.tap(find.text('Nuevo álbum…').last);
    await t.pumpAndSettle();
    await t.enterText(find.widgetWithText(TextFormField, 'Nombre'), 'Viaje a Bacalar');
    await t.tap(find.widgetWithText(FilledButton, 'Crear'));
    await t.pumpAndSettle();

    expect(find.text('Viaje a Bacalar'), findsOneWidget); // Quedó elegido.
    await t.enterText(find.widgetWithText(TextFormField, 'Título del día'), 'Laguna');
    await t.enterText(find.widgetWithText(TextFormField, '¿Qué pasó hoy?'), 'Siete colores.');
    await t.tap(find.text('Guardar'));
    await t.pumpAndSettle();

    expect(t.takeException(), isNull);
    expect(diario.entradas.single.albumId, albumes.albumes.single.id);
  });

  testWidgets('detalle con foto: el título va en blanco con sombra sobre un degradado oscuro',
      (t) async {
    final diario = DiarioEnMemoria();
    final guardada = await diario.guardar(entradaDePrueba(titulo: 'Atardecer', foto: 'x.jpg'));
    await t.pumpWidget(_app(
      dependenciasDePrueba(diario: diario),
      home: DetalleEntradaScreen(id: guardada.id!),
    ));
    await t.pumpAndSettle();

    final titulo = t.widget<Text>(find.descendant(
        of: find.byType(FlexibleSpaceBar), matching: find.text('Atardecer')));
    expect(titulo.style?.color, Colors.white);
    expect(titulo.style?.shadows, isNotEmpty);
    final degradado = t.widget<DecoratedBox>(find
        .descendant(of: find.byType(FlexibleSpaceBar), matching: find.byType(DecoratedBox))
        .last);
    expect((degradado.decoration as BoxDecoration).gradient, isA<LinearGradient>());
  });
}
