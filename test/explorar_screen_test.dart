import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:huellas/core/dependencias.dart';
import 'package:huellas/core/errors/app_exception.dart';
import 'package:huellas/core/routes/app_routes.dart';
import 'package:huellas/presentation/screens/explorar_screen.dart';
import 'package:intl/date_symbol_data_local.dart';

import 'helpers/dobles.dart';

/// Pruebas de la pantalla Explorar (RF14 y RNF05) con un servicio web falso:
/// no hace falta tener el servidor encendido.
void main() {
  setUpAll(() => initializeDateFormatting('es_MX'));

  const sinConexion = ServidorException(
      'No hay conexión con el servidor. Revisa tu Wi-Fi y la URL en Ajustes.');

  /// Abre Explorar dentro de una app como la real (rutas y textos en español).
  Future<void> abrirExplorar(WidgetTester t, ApiFalsa api) async {
    await t.pumpWidget(AppScope(
      dependencias: dependenciasDePrueba(api: api),
      child: MaterialApp(
        locale: const Locale('es', 'MX'),
        supportedLocales: const [Locale('es', 'MX')],
        localizationsDelegates: GlobalMaterialLocalizations.delegates,
        onGenerateRoute: AppRoutes.generar,
        home: const ExplorarScreen(),
      ),
    ));
    await t.pumpAndSettle();
  }

  testWidgets('sin conexión muestra el error con "Reintentar" y "Revisar ajustes"', (t) async {
    final api = ApiFalsa()..fallarCon = sinConexion;

    await abrirExplorar(t, api);

    expect(find.text('No se pudo conectar con el servidor'), findsOneWidget);
    expect(find.text(sinConexion.mensaje), findsOneWidget);
    expect(find.widgetWithText(FilledButton, 'Reintentar'), findsOneWidget);
    expect(find.widgetWithText(OutlinedButton, 'Revisar ajustes'), findsOneWidget);
    expect(api.llamadasListar, 1);
  });

  testWidgets('"Reintentar" vuelve a consultar y, si ya hay conexión, muestra la cuadrícula',
      (t) async {
    final api = ApiFalsa()
      ..fallarCon = sinConexion
      ..huellasServidor.add(huellaDePrueba(titulo: 'Atardecer en Progreso'));
    await abrirExplorar(t, api);

    // Sigue sin conexión: se consulta otra vez y el error se queda.
    await t.tap(find.text('Reintentar'));
    await t.pumpAndSettle();
    expect(api.llamadasListar, 2);
    expect(find.text('No se pudo conectar con el servidor'), findsOneWidget);

    // Vuelve la conexión.
    api.fallarCon = null;
    await t.tap(find.text('Reintentar'));
    await t.pumpAndSettle();

    expect(api.llamadasListar, 3);
    expect(find.text('No se pudo conectar con el servidor'), findsNothing);
    expect(find.byType(SliverGrid), findsOneWidget); // La cuadrícula de huellas.
    expect(find.text('Atardecer en Progreso'), findsOneWidget);
    expect(find.text('@enrique'), findsOneWidget);
    expect(find.text('Es la única huella'), findsOneWidget);
  });

  testWidgets('un error del servidor muestra su "detalle" en español', (t) async {
    final api = ApiFalsa()
      ..fallarCon = const ServidorException('El ánimo "furioso" no existe.', codigoHttp: 422);

    await abrirExplorar(t, api);

    expect(find.text('El servidor respondió con un error'), findsOneWidget);
    expect(find.text('El ánimo "furioso" no existe.'), findsOneWidget);
    expect(find.text('Reintentar'), findsOneWidget);
  });

  testWidgets('"Revisar ajustes" abre la pantalla de Ajustes', (t) async {
    final api = ApiFalsa()..fallarCon = sinConexion;
    await abrirExplorar(t, api);

    await t.tap(find.text('Revisar ajustes'));
    await t.pumpAndSettle();

    expect(find.text('URL del servidor'), findsOneWidget);
    expect(find.text('Probar conexión'), findsOneWidget);
  });

  testWidgets('sin huellas muestra el estado vacío', (t) async {
    await abrirExplorar(t, ApiFalsa());

    expect(find.text('Nadie ha compartido huellas todavía'), findsOneWidget);
  });
}
