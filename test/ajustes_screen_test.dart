import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:huellas/core/dependencias.dart';
import 'package:huellas/core/routes/app_routes.dart';
import 'package:huellas/domain/models/entrada_diario.dart';
import 'package:huellas/presentation/screens/ajustes_screen.dart';

import 'helpers/dobles.dart';

/// Pantalla de Ajustes con dobles en memoria (sin servidor ni SharedPreferences).
Widget _app(Dependencias deps) => AppScope(
      dependencias: deps,
      child: MaterialApp(
        locale: const Locale('es', 'MX'),
        supportedLocales: const [Locale('es', 'MX')],
        localizationsDelegates: GlobalMaterialLocalizations.delegates,
        onGenerateRoute: AppRoutes.generar,
        home: const AjustesScreen(),
      ),
    );

Finder get _campoAlias => find.widgetWithText(TextFormField, 'Alias');
Finder get _botonGuardar => find.text('Guardar y registrar');

void main() {
  testWidgets('RF15: "Guardar y registrar" envía las huellas que esperaban el alias',
      (t) async {
    await t.binding.setSurfaceSize(const Size(800, 1600));
    addTearDown(() => t.binding.setSurfaceSize(null));
    final diario = DiarioEnMemoria();
    final api = ApiFalsa();
    final preferencias = PreferenciasFalsas(); // Todavía sin alias.
    // Se guardó con "Compartir" antes de configurar el alias: quedó pendiente.
    await diario.guardar(entradaDePrueba(titulo: 'Sin alias', compartida: true));
    await t.pumpWidget(_app(dependenciasDePrueba(
      diario: diario,
      api: api,
      preferencias: preferencias,
    )));
    await t.pumpAndSettle();

    await t.enterText(_campoAlias, 'diego_99');
    await t.tap(_botonGuardar);
    await t.pumpAndSettle();

    expect(preferencias.id, 7);
    expect(api.huellasRegistradas.single.titulo, 'Sin alias');
    expect(diario.entradas.single.estadoSync, EstadoSync.sincronizada);
    expect(find.textContaining('Se envió 1 huella pendiente'), findsOneWidget);
  });

  testWidgets('al cambiar el alias con huellas ya compartidas se pide confirmación',
      (t) async {
    await t.binding.setSurfaceSize(const Size(800, 1600));
    addTearDown(() => t.binding.setSurfaceSize(null));
    final diario = DiarioEnMemoria();
    final api = ApiFalsa();
    final preferencias = PreferenciasFalsas(aliasGuardado: 'diego', id: 7);
    await diario.guardar(entradaDePrueba(
      titulo: 'Ya en el servidor',
      compartida: true,
      estadoSync: EstadoSync.sincronizada,
      remoteId: 41,
    ));
    await t.pumpWidget(_app(dependenciasDePrueba(
      diario: diario,
      api: api,
      preferencias: preferencias,
    )));
    await t.pumpAndSettle();

    await t.enterText(_campoAlias, 'otro_alias');
    await t.tap(_botonGuardar);
    await t.pumpAndSettle();
    expect(find.text('¿Cambiar tu alias?'), findsOneWidget);
    expect(find.textContaining('Tienes 1 huella compartida como @diego'), findsOneWidget);

    // Si cancela, no cambia nada.
    await t.tap(find.text('Cancelar'));
    await t.pumpAndSettle();
    expect(preferencias.aliasGuardado, 'diego');
    expect(api.aliasRegistrados, isEmpty);

    // Si confirma, se guarda y registra el alias nuevo.
    await t.tap(_botonGuardar);
    await t.pumpAndSettle();
    await t.tap(find.text('Cambiar'));
    await t.pumpAndSettle();
    expect(preferencias.aliasGuardado, 'otro_alias');
    expect(api.aliasRegistrados, ['otro_alias']);
  });

  testWidgets('cambiar sólo mayúsculas del alias no pide confirmación', (t) async {
    await t.binding.setSurfaceSize(const Size(800, 1600));
    addTearDown(() => t.binding.setSurfaceSize(null));
    final diario = DiarioEnMemoria();
    await diario.guardar(entradaDePrueba(
      compartida: true,
      estadoSync: EstadoSync.sincronizada,
      remoteId: 41,
    ));
    await t.pumpWidget(_app(dependenciasDePrueba(
      diario: diario,
      preferencias: PreferenciasFalsas(aliasGuardado: 'diego', id: 7),
    )));
    await t.pumpAndSettle();

    await t.enterText(_campoAlias, 'Diego');
    await t.tap(_botonGuardar);
    await t.pumpAndSettle();

    expect(find.text('¿Cambiar tu alias?'), findsNothing);
  });
}
