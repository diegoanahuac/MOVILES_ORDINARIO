import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:huellas/core/dependencias.dart';
import 'package:huellas/core/errors/app_exception.dart';
import 'package:huellas/core/routes/app_routes.dart';
import 'package:huellas/domain/models/entrada_diario.dart';
import 'package:intl/date_symbol_data_local.dart';

import 'helpers/dobles.dart';

/// La app empezando directo en la lista (sin la pantalla de Face ID), con
/// las rutas con nombre y el observador de rutas de la app real.
Widget _app(Dependencias deps) => AppScope(
      dependencias: deps,
      child: MaterialApp(
        locale: const Locale('es', 'MX'),
        supportedLocales: const [Locale('es', 'MX')],
        localizationsDelegates: GlobalMaterialLocalizations.delegates,
        navigatorObservers: [AppRoutes.observador],
        onGenerateRoute: AppRoutes.generar,
        onGenerateInitialRoutes: (_) =>
            [AppRoutes.generar(const RouteSettings(name: AppRoutes.lista))],
      ),
    );

/// Simula que el usuario sale de la app (segundo plano) y vuelve.
void _irASegundoPlano(WidgetTester t) {
  for (final estado in [
    AppLifecycleState.inactive,
    AppLifecycleState.hidden,
    AppLifecycleState.paused,
  ]) {
    t.binding.handleAppLifecycleStateChanged(estado);
  }
}

void _volverAPrimerPlano(WidgetTester t) {
  for (final estado in [
    AppLifecycleState.hidden,
    AppLifecycleState.inactive,
    AppLifecycleState.resumed,
  ]) {
    t.binding.handleAppLifecycleStateChanged(estado);
  }
}

const _sinConexion =
    ServidorException('No hay conexión con el servidor. Revisa tu Wi-Fi y la URL en Ajustes.');

/// Prueba de la lista de entradas con la navegación real (rutas con nombre,
/// Drawer y observador de rutas). Los repositorios son dobles en memoria.
void main() {
  setUpAll(() => initializeDateFormatting('es_MX'));

  testWidgets('al regresar a "Mis entradas" por el Drawer la lista se recarga', (t) async {
    final diario = DiarioEnMemoria();
    await t.pumpWidget(_app(dependenciasDePrueba(diario: diario)));
    await t.pumpAndSettle();
    expect(find.text('Todavía no escribes nada'), findsOneWidget);

    // Se va a Ajustes por el Drawer.
    await t.tap(find.byTooltip('Abrir menú de navegación'));
    await t.pumpAndSettle();
    await t.tap(find.text('Ajustes'));
    await t.pumpAndSettle();
    expect(find.text('URL del servidor'), findsOneWidget);

    // Mientras tanto aparece una entrada nueva en el diario.
    await diario.guardar(entradaDePrueba(titulo: 'Cenote Ik Kil'));

    // Regresa a la lista por el Drawer: se vuelve a consultar y ya sale.
    await t.tap(find.byTooltip('Abrir menú de navegación'));
    await t.pumpAndSettle();
    await t.tap(find.text('Mis entradas'));
    await t.pumpAndSettle();

    expect(find.text('Cenote Ik Kil'), findsOneWidget);
    expect(find.text('Todavía no escribes nada'), findsNothing);
  });

  testWidgets(
      'RF15: si el reenvío al abrir falla con un error inesperado, '
      'el botón "Reintentar envíos" vuelve a aparecer', (t) async {
    final diario = DiarioEnMemoria();
    await diario.guardar(entradaDePrueba(titulo: 'Pendiente', compartida: true));
    await t.pumpWidget(_app(dependenciasDePrueba(
      diario: diario,
      api: ApiQueRevienta(), // Como https:// contra un servidor HTTP.
      preferencias: PreferenciasFalsas(aliasGuardado: 'diego', id: 7),
    )));
    // Antes el indicador giraba para siempre y pumpAndSettle no terminaba.
    await t.pumpAndSettle();

    expect(find.byTooltip('Reintentar envíos'), findsOneWidget);
    expect(diario.entradas.single.intentosSync, 1); // Contó como intento (RN06).
  });

  testWidgets('RF15: al volver de segundo plano se reenvían las pendientes', (t) async {
    final diario = DiarioEnMemoria();
    final api = ApiFalsa()..fallarCon = _sinConexion;
    await diario.guardar(entradaDePrueba(titulo: 'Pendiente', compartida: true));
    await t.pumpWidget(_app(dependenciasDePrueba(
      diario: diario,
      api: api,
      preferencias: PreferenciasFalsas(aliasGuardado: 'diego', id: 7),
    )));
    await t.pumpAndSettle();
    // Al abrir no había conexión: sigue pendiente.
    expect(diario.entradas.single.estadoSync, EstadoSync.pendiente);

    // Un diálogo del sistema (Face ID, permisos) sólo pasa la app a
    // "inactive": eso no dispara el reenvío.
    t.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
    t.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await t.pumpAndSettle();
    expect(diario.entradas.single.intentosSync, 1);

    // El usuario sale de la app, vuelve el Wi-Fi y regresa.
    _irASegundoPlano(t);
    api.fallarCon = null;
    _volverAPrimerPlano(t);
    await t.pumpAndSettle();

    expect(api.huellasRegistradas.single.titulo, 'Pendiente');
    expect(diario.entradas.single.estadoSync, EstadoSync.sincronizada);
    expect(find.text('Se envió 1 huella pendiente'), findsOneWidget);
    expect(find.byTooltip('Reintentar envíos'), findsNothing);
  });
}
