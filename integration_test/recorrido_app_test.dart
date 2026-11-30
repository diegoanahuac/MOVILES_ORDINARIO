// Recorrido completo de la app en el simulador contra el servidor real; toma las capturas del reporte.
import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter/foundation.dart' show compute;
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:huellas/core/dependencias.dart';
import 'package:huellas/core/errors/app_exception.dart';
import 'package:huellas/data/datasources/diario_database.dart';
import 'package:huellas/data/repositories/album_repository_sqlite.dart';
import 'package:huellas/data/repositories/diario_repository_sqlite.dart';
import 'package:huellas/data/repositories/etiqueta_repository_sqlite.dart';
import 'package:huellas/domain/models/album.dart';
import 'package:huellas/domain/models/entrada_diario.dart';
import 'package:huellas/main.dart';
import 'package:huellas/services/api_service.dart';
import 'package:huellas/services/auth_service.dart';
import 'package:huellas/services/bitacora_service.dart';
import 'package:huellas/services/export_service.dart';
import 'package:huellas/services/location_service.dart';
import 'package:huellas/services/media_service.dart';
import 'package:huellas/services/preferencias_service.dart';
import 'package:huellas/services/speech_service.dart';
import 'package:huellas/services/sync_service.dart';
import 'package:image/image.dart' as img;
import 'package:integration_test/integration_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:intl/intl.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:uuid/uuid.dart';

import 'demo_fotos.dart';

const urlServidor = 'http://127.0.0.1:8000';
const urlSinServidor = 'http://127.0.0.1:8999';
const aliasDemo = 'diego';
const albumViaje = 'Viaje a Valladolid';
const tituloNueva = 'Cenote Zací en Valladolid';
const tituloSinConexion = 'Cena en el parque principal';

const tituloAjena = 'Tarde de lluvia en Izamal';

class MediaDemo extends MediaServiceImagePicker {
  MediaDemo(this.fotos);
  final List<String> fotos;
  int _i = 0;

  @override
  Future<String?> tomarFoto(OrigenFoto origen) => guardarFoto(fotos[_i++ % fotos.length]);

  Future<String> guardarFoto(String base64) async {
    final docs = await getApplicationDocumentsDirectory();
    final nombre = 'demo_${DateTime.now().microsecondsSinceEpoch}.jpg';
    final f = File(p.join(docs.path, 'fotos', nombre));
    await f.parent.create(recursive: true);
    await f.writeAsBytes(base64Decode(base64));
    return nombre;
  }
}

class VozDemo implements SpeechService {
  static const frase = 'Llegamos temprano a Valladolid y nadamos en el cenote Zací. '
      'El agua estaba fresca y después comimos lomitos en el centro.';

  bool _escuchando = false;
  void Function()? _fin;

  @override
  bool get escuchando => _escuchando;

  @override
  Future<void> iniciar({
    required void Function(String texto, bool esFinal) alTexto,
    required void Function() alTerminar,
    void Function(double nivel)? alNivel,
  }) async {
    _escuchando = true;
    _fin = alTerminar;
    final palabras = frase.split(' ');
    unawaited(() async {
      for (var i = 1; i <= palabras.length; i++) {
        await Future<void>.delayed(const Duration(milliseconds: 140));
        if (!_escuchando) return;
        alTexto(palabras.take(i).join(' '), i == palabras.length);
        alNivel?.call(2.0 + (i % 4) * 3);
      }
    }());
  }

  @override
  Future<void> detener() async {
    _escuchando = false;
    _fin?.call();
  }
}

class AuthDemo implements AuthService {
  @override
  Future<bool> autenticar() async {
    await Future<void>.delayed(const Duration(milliseconds: 3500));
    return true;
  }

  @override
  Future<bool> bloqueoActivado() async => true;
  @override
  Future<void> cambiarBloqueo(bool activado) async {}
  @override
  Future<bool> disponible() async => true;
}

class GpsConPausa extends LocationServiceGeolocator {
  @override
  Future<Ubicacion> obtenerActual() async {
    await Future<void>.delayed(const Duration(milliseconds: 1500));
    return super.obtenerActual();
  }
}

class ExportDemo implements ExportService {
  final _real = ExportServiceArchivos();
  bool hojaReal = false;
  final compartidos = <File>[];

  @override
  Future<File> exportarCsv(List<EntradaDiario> entradas, {List<Album> albumes = const []}) =>
      _real.exportarCsv(entradas, albumes: albumes);

  @override
  Future<File> exportarJson(List<EntradaDiario> entradas, {List<Album> albumes = const []}) =>
      _real.exportarJson(entradas, albumes: albumes);

  @override
  Future<void> compartirArchivo(File archivo, {Rect? origen}) async {
    compartidos.add(archivo);
    if (hojaReal) await _real.compartirArchivo(archivo, origen: origen);
  }
}

const menuDrawer = 'Abrir menú de navegación';

void main() {
  final binding = IntegrationTestWidgetsFlutterBinding.ensureInitialized();
  binding.framePolicy = LiveTestWidgetsFlutterBindingFramePolicy.fullyLive;

  final reloj = Stopwatch();

  var aligerando = Future<void>.value();

  Future<void> capturar(String nombre) async {
    debugPrint('HUELLAS_CAPTURA $nombre ${reloj.elapsed}');
    await binding.takeScreenshot(nombre);
    final datos = (binding.reportData!['screenshots'] as List<dynamic>).last as Map<String, dynamic>;
    final original = Uint8List.fromList((datos['bytes'] as List<dynamic>).cast<int>());
    aligerando = aligerando.then((_) async {
      datos['bytes'] = await compute(_pngDe8Bits, original);
    });
  }

  Future<void> esperar(WidgetTester t, [double segundos = 1.5]) async {
    final pasos = (segundos * 10).round();
    for (var i = 0; i < pasos; i++) {
      await t.pump(const Duration(milliseconds: 100));
    }
  }

  Future<void> esperarA(WidgetTester t, Finder finder, {double segundos = 20}) async {
    final limite = DateTime.now().add(Duration(milliseconds: (segundos * 1000).round()));
    while (DateTime.now().isBefore(limite)) {
      await t.pump(const Duration(milliseconds: 100));
      if (finder.evaluate().isNotEmpty) return;
    }
    fail('No apareció a tiempo: $finder');
  }

  Future<void> captura(WidgetTester t, String nombre, {double antes = 1.5}) async {
    await esperar(t, antes);
    await capturar(nombre);
    await esperar(t, 1.5);
  }

  Future<void> mostrar(WidgetTester t, Finder f) async {
    if (f.evaluate().isEmpty) {
      await t.scrollUntilVisible(f, 250, scrollable: find.byType(Scrollable).first);
    }
    for (final politica in [
      ScrollPositionAlignmentPolicy.keepVisibleAtEnd,
      ScrollPositionAlignmentPolicy.keepVisibleAtStart,
    ]) {
      final desplazamiento = Scrollable.ensureVisible(t.element(f),
          alignmentPolicy: politica, duration: const Duration(milliseconds: 300));
      await esperar(t, 0.4);
      await desplazamiento;
    }
  }

  Future<void> alInicio(WidgetTester t, Finder f) async {
    await mostrar(t, f);
    final desplazamiento =
        Scrollable.ensureVisible(t.element(f), duration: const Duration(milliseconds: 400));
    await esperar(t, 0.6);
    await desplazamiento;
  }

  Future<void> tocar(WidgetTester t, Finder f, {double despues = 0.8}) async {
    await mostrar(t, f);
    await t.tap(f);
    await esperar(t, despues);
  }

  void cerrarTeclado() => FocusManager.instance.primaryFocus?.unfocus();

  Future<void> escribir(WidgetTester t, Finder campo, String texto,
      {bool cerrar = true}) async {
    await mostrar(t, campo);
    await t.tap(campo);
    await esperar(t, 0.5);
    for (var i = 1; i <= texto.length; i++) {
      t.testTextInput.enterText(texto.substring(0, i));
      await t.pump(const Duration(milliseconds: 35));
    }
    await esperar(t, 0.4);
    if (cerrar) {
      cerrarTeclado();
      await esperar(t, 0.6);
    }
  }

  Future<void> irA(WidgetTester t, String opcion) async {
    await t.tap(find.byTooltip(menuDrawer));
    await esperar(t, 1);
    await t.tap(find.descendant(of: find.byType(Drawer), matching: find.text(opcion)));
    await esperar(t, 1.5);
  }

  Future<void> atras(WidgetTester t) async {
    await t.tap(find.byTooltip('Atrás'));
    await esperar(t, 0.3);
  }

  Future<void> ajustesAlFinal(WidgetTester t) async {
    await t.drag(find.byType(ListView).first, const Offset(0, -1600));
    await esperar(t, 1);
  }

  Finder campo(String etiqueta) => find.widgetWithText(TextFormField, etiqueta);
  final filtroAlbum = find.byType(DropdownButton<int?>);

  testWidgets('recorrido completo de Huellas 2.0', (t) async {
    await initializeDateFormatting('es_MX');
    final media = MediaDemo([fotoCenoteB64, fotoCatedralB64]);
    final baseDeDatos = DiarioDatabase();
    final repo = DiarioRepositorySqlite(baseDeDatos, media);
    final albumes = AlbumRepositorySqlite(baseDeDatos);
    final etiquetas = EtiquetaRepositorySqlite(baseDeDatos);
    final preferencias = PreferenciasServiceLocal();
    final api = ApiServiceHttp(http.Client(), preferencias);
    final bitacora = BitacoraServiceArchivo();
    final sync = SyncServiceApi(repo, api, preferencias, bitacora, media);
    final exportacion = ExportDemo();
    final deps = Dependencias(
      diario: repo,
      albumes: albumes,
      etiquetas: etiquetas,
      media: media,
      voz: VozDemo(),
      ubicacion: GpsConPausa(),
      auth: AuthDemo(),
      preferencias: preferencias,
      api: api,
      sync: sync,
      bitacora: bitacora,
      exportacion: exportacion,
    );

    addTearDown(() => preferencias.guardarUrlServidor(urlServidor));

    await _prepararSimulador(repo, albumes, baseDeDatos, preferencias, api, sync, bitacora);

    Future<EntradaDiario> entradaLocal(String titulo) async =>
        (await repo.obtenerTodas()).firstWhere((e) => e.titulo == titulo);

    reloj.start();
    debugPrint('HUELLAS_INICIO');
    await t.pumpWidget(HuellasApp(dependencias: deps));

    await esperarA(t, find.text('Tu diario es privado.'));
    await esperar(t, 1.2);
    await capturar('00_bloqueo_face_id');

    await esperarA(t, find.text('Todavía no escribes nada'));
    await captura(t, '01_lista_vacia', antes: 2);
    expect(find.text('Ánimo: todos'), findsOneWidget);
    expect(find.text('Álbum: todos'), findsOneWidget);
    await t.tap(find.byTooltip(menuDrawer));
    await captura(t, '02_menu_drawer', antes: 1.2);
    await t.tap(find.descendant(of: find.byType(Drawer), matching: find.text('Ajustes')));
    await esperar(t, 1.5);

    await esperarA(t, campo('Alias'));
    expect(find.text(urlServidor), findsOneWidget);
    await escribir(t, campo('Alias'), aliasDemo);
    await tocar(t, find.text('Guardar y registrar'));
    await esperarA(t, find.textContaining('Registrado como @$aliasDemo'));
    await t.drag(find.byType(ListView).first, const Offset(0, 800));
    await captura(t, '03_ajustes_alias_registrado', antes: 0.8);
    await tocar(t, find.text('Probar conexión'));
    await esperarA(t, find.text('Conexión correcta'));
    expect(find.textContaining('Servidor: en línea'), findsOneWidget);
    await captura(t, '03b_probar_conexion_exitosa', antes: 0.8);
    await tocar(t, find.text('Aceptar'));
    await irA(t, 'Mis entradas');

    await tocar(t, find.text('Nueva entrada'));
    await captura(t, '04_formulario_vacio');
    await tocar(t, find.text('Guardar'), despues: 0.5);
    expect(find.text('Ponle un título'), findsOneWidget);
    expect(find.text('Escribe o dicta algo'), findsOneWidget);
    await captura(t, '04b_validacion_formulario', antes: 0.8);

    await tocar(t, find.text('Agregar foto (cámara o galería)'), despues: 0.4);
    expect(find.text('Tomar foto'), findsOneWidget);
    await captura(t, '04c_elegir_foto_camara_o_galeria', antes: 0.8);
    await tocar(t, find.text('Elegir de la galería'), despues: 1.2);

    await escribir(t, campo('Título del día'), tituloNueva);
    expect(find.text('Ponle un título'), findsNothing);
    await tocar(t, find.byTooltip('Dictar con el micrófono'), despues: 0.3);
    await esperar(t, 1.4);
    await capturar('04d_dictado_en_curso');
    await esperar(t, VozDemo.frase.split(' ').length * 0.14);
    await tocar(t, find.byTooltip('Detener dictado'));
    expect(find.text('Escribe o dicta algo'), findsNothing);

    await tocar(t, find.text('😄 Feliz'));
    await t.drag(find.byType(SingleChildScrollView).first, const Offset(0, 1500));
    await captura(t, '05_formulario_lleno');

    for (var i = 0; i < 4; i++) {
      await tocar(t, find.byTooltip('Subir calificación'), despues: 0.35);
    }
    expect(find.widgetWithText(TextFormField, '9'), findsOneWidget);

    final hoy = DateTime.now();
    final diaElegido = hoy.subtract(const Duration(days: 2));
    await tocar(t, find.byIcon(Icons.event_outlined), despues: 1.2);
    if (diaElegido.month != hoy.month) {
      await tocar(t, find.byTooltip('Mes anterior'), despues: 1);
    }
    await tocar(t, find.text('${diaElegido.day}').last, despues: 0.5);
    await captura(t, '05b_calendario_espanol', antes: 0.8);
    await tocar(t, find.text('Aceptar'));

    await tocar(t, find.text('Sin álbum'), despues: 1);
    await tocar(t, find.text('Nuevo álbum…').last, despues: 1);
    await escribir(t, campo('Nombre'), albumViaje, cerrar: false);
    await escribir(t, campo('Descripción (opcional)'), 'Puente de noviembre');
    await captura(t, '05c_nuevo_album_desde_formulario', antes: 0.6);
    await tocar(t, find.text('Crear'), despues: 1.2);
    expect(find.text(albumViaje), findsWidgets);

    for (final etiqueta in ['viaje', 'cenote', 'valladolid']) {
      await escribir(t, campo('Agregar etiqueta'), etiqueta, cerrar: false);
      await t.testTextInput.receiveAction(TextInputAction.done);
      await esperar(t, 0.6);
    }
    cerrarTeclado();
    await tocar(t, find.text('Compartir esta huella'));
    await alInicio(t, find.text('¿Cómo te sentiste?'));
    final formulario = t.state<ScrollableState>(find.byType(Scrollable).first).position;
    final ajuste = formulario.animateTo(formulario.pixels + 28,
        duration: const Duration(milliseconds: 250), curve: Curves.easeOut);
    await esperar(t, 0.4);
    await ajuste;
    await captura(t, '05d_formulario_lleno_detalles');

    await t.tap(find.text('Guardar'));
    await esperar(t, 0.7);
    await capturar('06_obteniendo_ubicacion_gps');

    await esperarA(t, find.text('Huella compartida'), segundos: 30);
    await captura(t, '07_lista_entrada_sincronizada', antes: 0.6);
    final nueva = await entradaLocal(tituloNueva);
    expect(nueva.estadoSync, EstadoSync.sincronizada);
    expect(nueva.remoteId, isNotNull);
    expect(nueva.calificacion, 9);
    expect(nueva.etiquetas.map((e) => e.nombre), ['cenote', 'valladolid', 'viaje']);
    expect(DateUtils.isSameDay(nueva.fecha, diaElegido), isTrue);
    expect(nueva.tieneUbicacion, isTrue);

    await tocar(t, find.text(tituloNueva), despues: 0.5);
    await captura(t, '08_detalle_entrada', antes: 2);
    await t.drag(find.byType(CustomScrollView), const Offset(0, -650));
    await captura(t, '08b_detalle_mapa', antes: 5);

    await tocar(t, find.byTooltip('Eliminar'), despues: 0.5);
    expect(find.text('¿Eliminar esta entrada?'), findsOneWidget);
    await captura(t, '08c_confirmar_eliminar_entrada', antes: 0.8);
    await tocar(t, find.text('Cancelar'));

    await _sembrarRecuerdos(deps, media);
    await atras(t);
    await esperar(t, 1.2);

    await esperarA(t, find.text('Mañana en Chichén Itzá'));
    await captura(t, '08d_lista_con_recuerdos');
    await tocar(t, filtroAlbum, despues: 0.6);
    await captura(t, '08e_filtro_por_album', antes: 0.6);
    await tocar(t, find.text(albumViaje).last, despues: 1);
    expect(find.text('Atardecer en Izamal'), findsNothing);
    expect(find.text('Mañana en Chichén Itzá'), findsOneWidget);
    await captura(t, '08f_lista_filtrada_por_album', antes: 0.8);
    await tocar(t, filtroAlbum, despues: 0.6);
    await tocar(t, find.text('Todos').last, despues: 1);
    expect(find.text('Álbum: todos'), findsOneWidget);

    await irA(t, 'Álbumes');
    await esperarA(t, find.text(albumViaje));
    await captura(t, '09_albumes', antes: 1.5);
    await tocar(t, find.byTooltip('Opciones del álbum').last, despues: 0.6);
    await tocar(t, find.text('Eliminar álbum'), despues: 0.6);
    expect(find.textContaining('¿Eliminar el álbum'), findsOneWidget);
    await captura(t, '09b_confirmar_eliminar_album', antes: 0.8);
    await tocar(t, find.text('Cancelar'));
    await tocar(t, find.text(albumViaje), despues: 0.5);
    await captura(t, '10_album_detalle', antes: 2);
    await atras(t);
    await esperar(t, 1);

    await irA(t, 'Explorar');
    await esperarA(t, find.text(tituloNueva));
    expect(find.text('@$aliasDemo'), findsWidgets);
    expect(find.text('@enrique'), findsWidgets);
    expect(find.text('@rodrigo'), findsWidgets);
    await captura(t, '11_explorar', antes: 3);
    await tocar(t, find.text(tituloNueva), despues: 0.5);
    await esperarA(t, find.text('Ubicación aproximada'));
    expect(find.text('(tú)'), findsOneWidget);
    expect(find.byTooltip('Borrar del servidor'), findsOneWidget);
    await captura(t, '12_explorar_detalle', antes: 2);
    await t.drag(find.byType(ListView), const Offset(0, -600));
    await captura(t, '12b_explorar_detalle_mapa', antes: 5);
    await atras(t);
    await esperar(t, 1);
    await tocar(t, find.text(tituloAjena), despues: 0.5);
    await esperarA(t, find.text('Ubicación aproximada'));
    expect(find.text('@rodrigo'), findsWidgets);
    expect(find.byTooltip('Borrar del servidor'), findsNothing);
    await captura(t, '12c_explorar_huella_ajena', antes: 2);
    await atras(t);
    await esperar(t, 1);

    await irA(t, 'Ajustes');
    await escribir(t, campo('URL del servidor'), urlSinServidor);
    await tocar(t, find.text('Guardar y registrar'));
    await esperarA(t, find.textContaining('no se pudo registrar el alias'));
    await esperar(t, 2);
    await irA(t, 'Explorar');
    await esperarA(t, find.text('Revisar ajustes'));
    expect(find.text('Reintentar'), findsOneWidget);
    await captura(t, '13_explorar_error_sin_servidor');
    await tocar(t, find.text('Reintentar'), despues: 1.5);
    expect(find.text('Revisar ajustes'), findsOneWidget);
    await tocar(t, find.text('Revisar ajustes'), despues: 1.5);
    await esperarA(t, find.text('Probar conexión'));
    await tocar(t, find.text('Probar conexión'));
    await esperarA(t, find.text('Sin conexión'));
    await captura(t, '13b_probar_conexion_fallida', antes: 0.8);
    await tocar(t, find.text('Aceptar'));

    await irA(t, 'Mis entradas');
    await tocar(t, find.text('Nueva entrada'), despues: 1);
    await tocar(t, find.text('Agregar foto (cámara o galería)'), despues: 1);
    await tocar(t, find.text('Elegir de la galería'), despues: 1);
    await escribir(t, campo('Título del día'), tituloSinConexion);
    await escribir(t, campo('¿Qué pasó hoy?'),
        'Probamos marquesitas frente a la catedral de San Servasio. Había música y mucha gente.');
    await tocar(t, find.text('😄 Feliz'));
    await tocar(t, find.text('Sin álbum'), despues: 1);
    await tocar(t, find.text(albumViaje).last);
    await tocar(t, find.widgetWithText(ActionChip, 'viaje'));
    await tocar(t, find.text('Compartir esta huella'));
    await tocar(t, find.text('Guardar'), despues: 0.5);
    await esperarA(t, find.text('Sin conexión: se guardó y se enviará después.'), segundos: 30);
    await captura(t, '14_entrada_pendiente_sin_conexion', antes: 1);
    var sinConexion = await entradaLocal(tituloSinConexion);
    expect(sinConexion.estadoSync, EstadoSync.pendiente);
    expect(sinConexion.intentosSync, 1);

    for (var i = 0; i < 2; i++) {
      await esperarA(t, find.byTooltip('Reintentar envíos'));
      await tocar(t, find.byTooltip('Reintentar envíos'), despues: 1.5);
    }
    await esperarA(t, find.byTooltip('Reintentar envíos'));
    sinConexion = await entradaLocal(tituloSinConexion);
    expect(sinConexion.estadoSync, EstadoSync.error);
    expect(sinConexion.intentosSync, 3);
    expect(find.text('No se pudo enviar: sin conexión con el servidor'), findsOneWidget);
    await captura(t, '14b_error_tras_3_intentos', antes: 0.8);

    await irA(t, 'Ajustes');
    await escribir(t, campo('URL del servidor'), urlServidor);
    await tocar(t, find.text('Guardar y registrar'));
    await esperarA(t, find.textContaining('Registrado como @$aliasDemo'));
    await esperar(t, 2);
    expect(await preferencias.urlServidor(), urlServidor);

    await irA(t, 'Mis entradas');
    await esperarA(t, find.byTooltip('Reintentar envíos'));
    await esperar(t, 1);
    await tocar(t, find.byTooltip('Reintentar envíos'), despues: 0.3);
    await esperarA(t, find.text('Se envió 1 huella'));
    await captura(t, '14c_reintentar_envios_sincronizada', antes: 0.8);
    sinConexion = await entradaLocal(tituloSinConexion);
    expect(sinConexion.estadoSync, EstadoSync.sincronizada);

    await irA(t, 'Ajustes');
    await ajustesAlFinal(t);
    await tocar(t, find.text('Bitácora de sincronización'), despues: 0.5);
    await esperarA(t, find.textContaining('sync_log.txt'));
    await captura(t, '15_bitacora_sincronizacion');
    expect((await bitacora.leer()).length, greaterThanOrEqualTo(5));
    await atras(t);
    await esperar(t, 1);

    await tocar(t, find.text('Exportar a CSV'), despues: 0.3);
    await esperarA(t, find.textContaining('.csv'));
    expect(find.text('Bitácora de sincronización'), findsOneWidget);
    await captura(t, '16_exportar_csv', antes: 0.8);
    await tocar(t, find.text('Exportar a JSON'), despues: 0.3);
    await esperarA(t, find.textContaining('.json'));
    await captura(t, '16b_exportar_json', antes: 0.8);
    await _revisarExportaciones(repo, exportacion);

    await irA(t, 'Mapa de recuerdos');
    await esperarA(t, find.textContaining('recuerdos en el mapa'));
    await captura(t, '17_mapa_de_recuerdos', antes: 7);
    await irA(t, 'Acerca de');
    expect(find.text('Huellas 2.0'), findsOneWidget);
    expect(find.text('Versión 2.0'), findsOneWidget);
    for (final nombre in ['Diego Kamil Olea Ruiz', 'Enrique López Cruz', 'Rodrigo Sánchez González']) {
      expect(find.text(nombre), findsOneWidget);
    }
    await captura(t, '18_acerca_de');

    await irA(t, 'Ajustes');
    await ajustesAlFinal(t);
    exportacion.hojaReal = true;
    await tocar(t, find.text('Exportar a CSV'), despues: 3);
    debugPrint('HUELLAS_MARCA_HOJA_COMPARTIR ${reloj.elapsed}');
    await esperar(t, 6);
    debugPrint('HUELLAS_FIN ${reloj.elapsed}');

    await aligerando;
    final capturas = binding.reportData!['screenshots'] as List<dynamic>;
    final bytes = capturas.fold<int>(0, (suma, c) => suma + ((c as Map)['bytes'] as List).length);
    debugPrint('HUELLAS_CAPTURAS ${capturas.length} capturas, ${(bytes / 1048576).toStringAsFixed(1)} MB');
  });
}

Future<void> _prepararSimulador(
  DiarioRepositorySqlite repo,
  AlbumRepositorySqlite albumes,
  DiarioDatabase baseDeDatos,
  PreferenciasService preferencias,
  ApiService api,
  SyncService sync,
  BitacoraService bitacora,
) async {
  await preferencias.guardarUrlServidor(urlServidor);
  final anteriores = await repo.obtenerTodas();
  if (anteriores.any((e) => e.remoteId != null)) {
    try {
      final usuario = await api.registrarUsuario(aliasDemo);
      await preferencias.guardarAlias(usuario.alias);
      await preferencias.guardarUsuarioId(usuario.id);
    } on AppException catch (e) {
      debugPrint('No se pudo registrar el alias para limpiar el servidor: ${e.mensaje}');
    }
  }
  for (final e in anteriores) {
    if (e.remoteId != null) {
      final borrada = await sync.eliminarDelServidor(e);
      debugPrint('Limpieza: huella remota ${e.remoteId} «${e.titulo}» borrada: $borrada');
    }
    await repo.eliminar(e);
  }
  for (final album in await albumes.obtenerTodos()) {
    await albumes.eliminar(album.id!);
  }
  final db = await baseDeDatos.database;
  await db.delete(DiarioDatabase.tablaEtiquetas);
  await bitacora.limpiar();
  final exportaciones =
      Directory(p.join((await getApplicationDocumentsDirectory()).path, 'exportaciones'));
  if (await exportaciones.exists()) await exportaciones.delete(recursive: true);

  final prefs = await SharedPreferences.getInstance();
  await prefs.remove('alias');
  await prefs.remove('usuario_id');
}

Future<void> _sembrarRecuerdos(Dependencias deps, MediaDemo media) async {
  final viaje = (await deps.albumes.obtenerTodos()).firstWhere((a) => a.nombre == albumViaje);
  final pueblos = await deps.albumes.crear('Pueblos mágicos',
      descripcion: 'Escapadas de fin de semana cerca de Mérida');
  final playas = await deps.albumes.crear('Playas de Yucatán',
      descripcion: 'Domingos de mar con la familia');
  Future<List<int>> etiquetas(List<String> nombres) async =>
      [for (final n in nombres) (await deps.etiquetas.crearOObtener(n)).id!];
  final hoy = DateTime.now();
  DateTime hace(int dias, int hora, int minuto) {
    final d = hoy.subtract(Duration(days: dias));
    return DateTime(d.year, d.month, d.day, hora, minuto);
  }

  final ejemplos = [
    (
      titulo: 'Zona arqueológica de Ek Balam',
      contenido: 'Subimos a la Acrópolis y desde arriba se veía la selva completa.',
      fecha: hace(1, 10, 30),
      foto: fotoEkBalamB64,
      lat: 20.8913, lon: -88.1366,
      animo: EstadoAnimo.feliz, calificacion: 10,
      album: viaje.id, tags: ['viaje', 'zona arqueológica'],
    ),
    (
      titulo: 'Calzada de los Frailes',
      contenido: 'Llegamos por la tarde y caminamos por la calzada hasta el convento de San Bernardino.',
      fecha: hace(3, 19, 40),
      foto: fotoCalzadaB64,
      lat: 20.6866, lon: -88.2071,
      animo: EstadoAnimo.cansado, calificacion: 7,
      album: viaje.id, tags: ['viaje', 'valladolid'],
    ),
    (
      titulo: 'Mañana en Chichén Itzá',
      contenido: 'Llegamos a la apertura para ver El Castillo sin tanta gente. Hacía mucho calor.',
      fecha: hace(4, 8, 15),
      foto: fotoChichenB64,
      lat: 20.6843, lon: -88.5678,
      animo: EstadoAnimo.feliz, calificacion: 9,
      album: viaje.id, tags: ['viaje', 'zona arqueológica'],
    ),
    (
      titulo: 'Atardecer en Izamal',
      contenido: 'Caminamos por el convento amarillo y vimos el atardecer desde los arcos.',
      fecha: hace(8, 18, 20),
      foto: fotoIzamalB64,
      lat: 20.9314, lon: -89.0179,
      animo: EstadoAnimo.tranquilo, calificacion: 8,
      album: pueblos.id, tags: ['pueblo mágico'],
    ),
    (
      titulo: 'Malecón de Progreso',
      contenido: 'Un domingo de playa con la familia y marquesitas al final del día.',
      fecha: hace(12, 12, 0),
      foto: fotoProgresoB64,
      lat: 21.2830, lon: -89.6650,
      animo: EstadoAnimo.feliz, calificacion: 9,
      album: playas.id, tags: ['playa'],
    ),
  ];
  for (final e in ejemplos) {
    await deps.diario.guardar(
      EntradaDiario(
        uuid: const Uuid().v4(),
        titulo: e.titulo,
        contenido: e.contenido,
        fecha: e.fecha,
        foto: await media.guardarFoto(e.foto),
        latitud: e.lat,
        longitud: e.lon,
        precision: 10,
        animo: e.animo,
        calificacion: e.calificacion,
        albumId: e.album,
      ),
      etiquetaIds: await etiquetas(e.tags),
    );
  }
}

Future<void> _revisarExportaciones(DiarioRepositorySqlite repo, ExportDemo exportacion) async {
  final total = (await repo.obtenerTodas()).length;
  final carpeta = p.join((await getApplicationDocumentsDirectory()).path, 'exportaciones');
  final fecha = DateFormat('yyyyMMdd').format(DateTime.now());
  final csv = File(p.join(carpeta, 'huellas_$fecha.csv'));
  final json = File(p.join(carpeta, 'huellas_$fecha.json'));
  expect(await csv.exists(), isTrue, reason: 'Falta ${csv.path}');
  expect(await json.exists(), isTrue, reason: 'Falta ${json.path}');
  expect(exportacion.compartidos.map((f) => f.path), [csv.path, json.path]);

  final bytesCsv = await csv.readAsBytes();
  expect(bytesCsv.take(3), [0xEF, 0xBB, 0xBF]);
  final lineasCsv = utf8.decode(bytesCsv).trim().split('\r\n');
  expect(lineasCsv.first, startsWith('id,uuid,fecha,titulo,contenido'));
  expect(lineasCsv.length, total + 1);
  final lista = jsonDecode(await json.readAsString()) as List<dynamic>;
  expect(lista, hasLength(total));
  debugPrint('HUELLAS_EXPORTACION ${csv.path} (${await csv.length()} bytes, '
      '${lineasCsv.length - 1} entradas)');
  debugPrint('HUELLAS_EXPORTACION ${json.path} (${await json.length()} bytes, '
      '${lista.length} entradas)');
}

Uint8List _pngDe8Bits(Uint8List png) {
  final imagen = img.decodePng(png);
  if (imagen == null) return png;
  final ligera = imagen.convert(format: img.Format.uint8, numChannels: 3)
    ..iccProfile = imagen.iccProfile;
  return img.encodePng(ligera);
}
