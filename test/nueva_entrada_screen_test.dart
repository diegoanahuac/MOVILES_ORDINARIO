import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:huellas/core/dependencias.dart';
import 'package:huellas/domain/models/entrada_diario.dart';
import 'package:huellas/presentation/screens/nueva_entrada_screen.dart';
import 'package:intl/date_symbol_data_local.dart';

import 'helpers/dobles.dart';

/// Pruebas del formulario de nueva entrada (RF02): validaciones del título y
/// el texto (RN01) y de la calificación del día (RN02), y el guardado.
/// Los repositorios, el GPS y el micrófono son dobles en memoria.
void main() {
  setUpAll(() => initializeDateFormatting('es_MX'));

  late EtiquetasEnMemoria etiquetas;
  late DiarioEnMemoria diario;

  /// Lo que regresó el formulario al cerrarse (la entrada guardada o null).
  Object? resultado;

  final campoTitulo = find.widgetWithText(TextFormField, 'Título del día');
  final campoTexto = find.widgetWithText(TextFormField, '¿Qué pasó hoy?');
  final campoCalificacion = find.widgetWithText(TextFormField, 'Calificación del día (1 a 10)');

  String textoDe(WidgetTester t, Finder campo) =>
      t.widget<TextFormField>(campo).controller!.text;

  /// Abre el formulario desde una pantalla vacía, como lo hace la lista. Por
  /// omisión la pantalla es alta para que todo el formulario quepa.
  Future<void> abrirFormulario(WidgetTester t, {Size pantalla = const Size(800, 2200)}) async {
    await t.binding.setSurfaceSize(pantalla);
    addTearDown(() => t.binding.setSurfaceSize(null));

    etiquetas = EtiquetasEnMemoria();
    diario = DiarioEnMemoria(etiquetas);
    resultado = null;

    await t.pumpWidget(AppScope(
      dependencias: dependenciasDePrueba(diario: diario, etiquetas: etiquetas),
      child: MaterialApp(
        locale: const Locale('es', 'MX'),
        supportedLocales: const [Locale('es', 'MX')],
        localizationsDelegates: GlobalMaterialLocalizations.delegates,
        home: Builder(
          builder: (context) => Scaffold(
            body: Center(
              child: TextButton(
                onPressed: () async {
                  resultado = await Navigator.push(
                      context, MaterialPageRoute(builder: (_) => const NuevaEntradaScreen()));
                },
                child: const Text('Abrir formulario'),
              ),
            ),
          ),
        ),
      ),
    ));
    await t.tap(find.text('Abrir formulario'));
    await t.pumpAndSettle();
  }

  testWidgets('RN01: título corto y texto vacío muestran su error y no se guarda', (t) async {
    await abrirFormulario(t);

    await t.enterText(campoTitulo, 'ab');
    await t.tap(find.text('Guardar'));
    await t.pumpAndSettle();

    expect(find.text('El título debe tener al menos 3 caracteres'), findsOneWidget);
    expect(find.text('Escribe o dicta algo'), findsOneWidget);
    expect(diario.entradas, isEmpty);
    expect(find.byType(NuevaEntradaScreen), findsOneWidget); // Sigue abierto.

    // Sólo espacios tampoco cuenta como título.
    await t.enterText(campoTitulo, '     ');
    await t.tap(find.text('Guardar'));
    await t.pumpAndSettle();
    expect(find.text('Ponle un título'), findsOneWidget);
  });

  testWidgets('RN01 también se valida si el título quedó fuera de la pantalla', (t) async {
    // Pantalla baja, como el iPhone en horizontal.
    await abrirFormulario(t, pantalla: const Size(800, 400));
    await t.enterText(campoTexto, 'Fuimos a Progreso.');

    // Se baja hasta el final del formulario: el título ya no se ve.
    await t.drag(find.byType(SingleChildScrollView), const Offset(0, -3000));
    await t.pumpAndSettle();
    await t.tap(find.text('Guardar'));
    await t.pumpAndSettle();

    expect(find.text('Ponle un título'), findsOneWidget);
    expect(diario.entradas, isEmpty);
    expect(find.byType(NuevaEntradaScreen), findsOneWidget);
  });

  testWidgets('RN02: la calificación debe ser un entero de 1 a 10', (t) async {
    await abrirFormulario(t);
    expect(textoDe(t, campoCalificacion), '5'); // Valor por omisión.

    // El error aparece en cuanto se escribe algo fuera de rango.
    await t.enterText(campoCalificacion, '11');
    await t.pump();
    expect(find.text('La calificación va del 1 al 10'), findsOneWidget);

    await t.enterText(campoCalificacion, '0');
    await t.pump();
    expect(find.text('La calificación va del 1 al 10'), findsOneWidget);

    await t.enterText(campoCalificacion, '');
    await t.pump();
    expect(find.text('Califica tu día del 1 al 10'), findsOneWidget);

    // Con título y texto válidos, la calificación vacía impide guardar.
    await t.enterText(campoTitulo, 'Día de playa');
    await t.enterText(campoTexto, 'Fuimos a Progreso.');
    await t.tap(find.text('Guardar'));
    await t.pumpAndSettle();
    expect(diario.entradas, isEmpty);

    // El campo sólo acepta dígitos (el punto se descarta).
    await t.enterText(campoCalificacion, '7.5');
    await t.pump();
    expect(textoDe(t, campoCalificacion), '75');
    await t.enterText(campoCalificacion, '7');
    await t.pump();
    expect(find.text('La calificación va del 1 al 10'), findsNothing);
    expect(find.text('Califica tu día del 1 al 10'), findsNothing);
  });

  testWidgets('RN02: los botones − y + no se salen del rango 1 a 10', (t) async {
    await abrirFormulario(t);

    await t.tap(find.byTooltip('Subir calificación'));
    await t.pump();
    expect(textoDe(t, campoCalificacion), '6');

    await t.enterText(campoCalificacion, '10');
    await t.tap(find.byTooltip('Subir calificación'));
    await t.pump();
    expect(textoDe(t, campoCalificacion), '10');

    await t.enterText(campoCalificacion, '1');
    await t.tap(find.byTooltip('Bajar calificación'));
    await t.pump();
    expect(textoDe(t, campoCalificacion), '1');
  });

  testWidgets('con datos válidos guarda la entrada con calificación, GPS y etiquetas', (t) async {
    await abrirFormulario(t);

    await t.enterText(campoTitulo, '  Día de playa  ');
    await t.enterText(campoTexto, 'Fuimos a Progreso con mis amigos.');
    await t.enterText(campoCalificacion, '9');
    await t.enterText(find.widgetWithText(TextField, 'Agregar etiqueta'), 'viaje');
    await t.tap(find.byTooltip('Agregar etiqueta'));
    await t.pump();
    expect(find.text('#viaje'), findsOneWidget);

    await t.tap(find.text('Guardar'));
    await t.pumpAndSettle();

    expect(find.byType(NuevaEntradaScreen), findsNothing); // Se cerró.
    final guardada = resultado as EntradaDiario;
    expect(guardada.id, isNotNull);
    expect(guardada.titulo, 'Día de playa'); // Sin espacios de los extremos.
    expect(guardada.calificacion, 9);
    expect(guardada.latitud, 21.04467); // En el teléfono se guarda exacta.
    expect(guardada.etiquetas.single.nombre, 'viaje');
    expect(guardada.compartida, isFalse);
    expect(guardada.estadoSync, EstadoSync.local); // RN04: privada.
    expect(guardada.uuid, hasLength(36)); // RN13: UUID v4.
    expect(diario.entradas, hasLength(1));
  });
}
