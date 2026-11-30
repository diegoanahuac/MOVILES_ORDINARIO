// Graba el video 1 en el simulador: recorre la app escena por escena según el guion de los videos.
import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:huellas/core/dependencias.dart';
import 'package:huellas/data/datasources/diario_database.dart';
import 'package:huellas/data/repositories/album_repository_sqlite.dart';
import 'package:huellas/data/repositories/diario_repository_sqlite.dart';
import 'package:huellas/data/repositories/etiqueta_repository_sqlite.dart';
import 'package:huellas/domain/models/album.dart';
import 'package:huellas/domain/models/entrada_diario.dart';
import 'package:huellas/main.dart';
import 'package:huellas/presentation/widgets/album_tarjeta.dart';
import 'package:huellas/presentation/widgets/entrada_card.dart';
import 'package:huellas/services/api_service.dart';
import 'package:huellas/services/auth_service.dart';
import 'package:huellas/services/bitacora_service.dart';
import 'package:huellas/services/export_service.dart';
import 'package:huellas/services/location_service.dart';
import 'package:huellas/services/media_service.dart';
import 'package:huellas/services/preferencias_service.dart';
import 'package:huellas/services/speech_service.dart';
import 'package:huellas/services/sync_service.dart';
import 'package:integration_test/integration_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:uuid/uuid.dart';

import 'demo_fotos.dart';

const urlServidor = 'http://127.0.0.1:8000';
const aliasDemo = 'diego';
const albumViaje = 'Viaje a Valladolid';
const albumNuevo = 'Cenotes de Yucatán';
const descripcionAlbumNuevo = 'Fin de semana en Valladolid';
const tituloNueva = 'Cenote Zací en Valladolid';
const textoNueva = 'Nadamos en el cenote Zací. El agua estaba fresca y después comimos en el centro.';
const tituloSinConexion = 'Cena en el parque principal';
const textoSinConexion = 'Marquesitas frente a la catedral de San Servasio.';

const tituloAjena = 'Atardecer en el malecón de Progreso';

const menuDrawer = 'Abrir menú de navegación';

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
  }

  @override
  Future<void> detener() async {
    _escuchando = false;
    _fin?.call();
  }
}

class AuthDemo implements AuthService {
  final permiso = Completer<void>();

  @override
  Future<bool> autenticar() async {
    await permiso.future;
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

  @override
  Future<File> exportarCsv(List<EntradaDiario> entradas, {List<Album> albumes = const []}) =>
      _real.exportarCsv(entradas, albumes: albumes);

  @override
  Future<File> exportarJson(List<EntradaDiario> entradas, {List<Album> albumes = const []}) =>
      _real.exportarJson(entradas, albumes: albumes);

  @override
  Future<void> compartirArchivo(File archivo, {Rect? origen}) async {
    if (hojaReal) await _real.compartirArchivo(archivo, origen: origen);
  }
}

class _Toque {
  _Toque(this.posicion, this.inicio, {this.zona});
  Offset posicion;
  final Duration inicio;
  Duration? fin;

  final Rect? zona;
  bool get senal => zona != null;
}

class Toques extends ChangeNotifier {
  final _reloj = Stopwatch()..start();
  final _porPuntero = <int, _Toque>{};
  final lista = <_Toque>[];

  Duration get ahora => _reloj.elapsed;

  void bajar(int puntero, Offset posicion) {
    final toque = _Toque(posicion, ahora);
    _porPuntero[puntero] = toque;
    lista.add(toque);
    notifyListeners();
  }

  void mover(int puntero, Offset posicion) {
    _porPuntero[puntero]?.posicion = posicion;
    notifyListeners();
  }

  void subir(int puntero) {
    _porPuntero.remove(puntero)?.fin = ahora;
    notifyListeners();
  }

  void senalar(Rect zona, Duration duracion) {
    lista.add(_Toque(zona.center, ahora, zona: zona)..fin = ahora + duracion);
    notifyListeners();
  }

  bool limpiar() {
    lista.removeWhere((x) => x.fin != null && ahora - x.fin! > const Duration(milliseconds: 500));
    return lista.isNotEmpty;
  }
}

class CapaDeToques extends StatefulWidget {
  const CapaDeToques({super.key, required this.toques, required this.child});

  final Toques toques;
  final Widget child;

  @override
  State<CapaDeToques> createState() => _CapaDeToquesState();
}

class _CapaDeToquesState extends State<CapaDeToques> with SingleTickerProviderStateMixin {
  late final Ticker _ticker = createTicker((_) {
    final quedan = widget.toques.limpiar();
    setState(() {});
    if (!quedan) _ticker.stop();
  });

  void _cambio() {
    if (!_ticker.isActive) _ticker.start();
  }

  @override
  void initState() {
    super.initState();
    widget.toques.addListener(_cambio);
  }

  @override
  void dispose() {
    widget.toques.removeListener(_cambio);
    _ticker.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final toques = widget.toques;
    return Directionality(
      textDirection: TextDirection.ltr,
      child: Listener(
        behavior: HitTestBehavior.translucent,
        onPointerDown: (e) => toques.bajar(e.pointer, e.position),
        onPointerMove: (e) => toques.mover(e.pointer, e.position),
        onPointerUp: (e) => toques.subir(e.pointer),
        onPointerCancel: (e) => toques.subir(e.pointer),
        child: Stack(fit: StackFit.expand, children: [
          widget.child,
          IgnorePointer(child: CustomPaint(painter: _PintorDeToques(toques))),
        ]),
      ),
    );
  }
}

class _PintorDeToques extends CustomPainter {
  _PintorDeToques(this.toques);
  final Toques toques;

  @override
  void paint(Canvas canvas, Size size) {
    final ahora = toques.ahora;
    for (final x in toques.lista) {
      final desde = (ahora - x.inicio).inMicroseconds / 1e6;
      final aparecer = (desde / (x.senal ? 0.18 : 0.06)).clamp(0.0, 1.0);
      final fin = x.fin;
      final desaparecer = fin == null || ahora < fin
          ? 1.0
          : 1 - ((ahora - fin).inMicroseconds / 1e6 / 0.35).clamp(0.0, 1.0);
      final a = aparecer * desaparecer;
      if (a <= 0) continue;
      if (x.senal) {
        final z = x.zona!;
        final margen = 7 + 2.5 * math.sin(desde * 2 * math.pi / 1.1);
        final ancho = math.max(z.width, 34.0) + 2 * margen;
        final alto = math.max(z.height, 34.0) + 2 * margen;
        final caja = Rect.fromCenter(center: z.center, width: ancho, height: alto);
        final forma = RRect.fromRectAndRadius(caja, Radius.circular(math.min(ancho, alto) / 2));
        canvas.drawRRect(forma, Paint()..color = const Color(0xFFE8833A).withValues(alpha: 0.12 * a));
        canvas.drawRRect(
            forma,
            Paint()
              ..style = PaintingStyle.stroke
              ..strokeWidth = 3.5
              ..color = const Color(0xFFE8833A).withValues(alpha: 0.95 * a));
      } else {
        final r = fin == null ? 21.0 : 21.0 + 8 * (1 - desaparecer);
        canvas.drawCircle(x.posicion, r, Paint()..color = Colors.black.withValues(alpha: 0.22 * a));
        canvas.drawCircle(
            x.posicion,
            r,
            Paint()
              ..style = PaintingStyle.stroke
              ..strokeWidth = 2.5
              ..color = Colors.white.withValues(alpha: 0.9 * a));
      }
    }
  }

  @override
  bool shouldRepaint(_PintorDeToques oldDelegate) => true;
}

void main() {
  final binding = IntegrationTestWidgetsFlutterBinding.ensureInitialized();
  binding.framePolicy = LiveTestWidgetsFlutterBindingFramePolicy.fullyLive;
  binding.shouldPropagateDevicePointerEvents = true;

  final toques = Toques();
  var siguientePuntero = 100;

  TestGesture nuevoGesto() => TestGesture(
        pointer: siguientePuntero++,
        dispatcher: (evento) async =>
            binding.handlePointerEventForSource(evento, source: TestBindingEventSource.device),
      );

  void marca(String texto) => debugPrint('$texto ${DateTime.now().microsecondsSinceEpoch}');

  Future<void> esperar(WidgetTester t, [double segundos = 1.0]) async {
    final reloj = Stopwatch()..start();
    final total = Duration(microseconds: (segundos * 1e6).round());
    while (reloj.elapsed < total) {
      final falta = total - reloj.elapsed;
      await t.pump(falta < const Duration(milliseconds: 50) ? falta : const Duration(milliseconds: 50));
    }
  }

  Future<void> esperarA(WidgetTester t, Finder finder, {double segundos = 20}) async {
    final limite = DateTime.now().add(Duration(milliseconds: (segundos * 1000).round()));
    while (DateTime.now().isBefore(limite)) {
      await t.pump(const Duration(milliseconds: 50));
      if (finder.evaluate().isNotEmpty) return;
    }
    fail('No apareció a tiempo: $finder');
  }

  Future<void> esperarQueSeVaya(WidgetTester t, Finder finder, {double segundos = 10}) async {
    final limite = DateTime.now().add(Duration(milliseconds: (segundos * 1000).round()));
    while (DateTime.now().isBefore(limite)) {
      await t.pump(const Duration(milliseconds: 50));
      if (finder.evaluate().isEmpty) return;
    }
    fail('No se fue a tiempo: $finder');
  }

  Future<void> sinAvisos(WidgetTester t) => esperarQueSeVaya(t, find.byType(SnackBar));

  Future<void> mostrar(WidgetTester t, Finder f) async {
    if (f.evaluate().isEmpty) {
      await t.scrollUntilVisible(f, 250, scrollable: find.byType(Scrollable).first);
    }
    final elemento = t.element(f);
    final scrollable = Scrollable.maybeOf(elemento);
    final vista = scrollable?.context.findRenderObject();
    if (scrollable == null || vista is! RenderBox) return;
    final area = vista.localToGlobal(Offset.zero) & vista.size;
    final rect = t.getRect(f);
    if (rect.top >= area.top - 0.5 &&
        rect.bottom <= area.bottom + 0.5 &&
        rect.left >= area.left - 0.5 &&
        rect.right <= area.right + 0.5) {
      return;
    }
    for (final politica in [
      ScrollPositionAlignmentPolicy.keepVisibleAtEnd,
      ScrollPositionAlignmentPolicy.keepVisibleAtStart,
    ]) {
      final desplazamiento = Scrollable.ensureVisible(elemento,
          alignmentPolicy: politica, duration: const Duration(milliseconds: 450), curve: Curves.easeInOut);
      await esperar(t, 0.5);
      await desplazamiento;
    }
  }

  Future<void> tocar(WidgetTester t, Finder f, {double despues = 1.0}) async {
    await mostrar(t, f);
    final gesto = nuevoGesto();
    await gesto.down(t.getCenter(f));
    await t.pump(const Duration(milliseconds: 100));
    await gesto.up();
    await esperar(t, despues);
  }

  Future<void> senalar(WidgetTester t, Finder f, {double segundos = 1.4}) async {
    await mostrar(t, f);
    toques.senalar(t.getRect(f), Duration(milliseconds: (segundos * 1000).round()));
    await esperar(t, segundos + 0.35);
  }

  void cerrarTeclado() => FocusManager.instance.primaryFocus?.unfocus();

  Future<void> escribir(WidgetTester t, Finder campo, String texto,
      {bool cerrar = true, int ms = 70}) async {
    await mostrar(t, campo);
    final editable = t.widget<EditableText>(
        find.descendant(of: campo, matching: find.byType(EditableText)).first);
    if (!editable.focusNode.hasFocus) await tocar(t, campo, despues: 0.7);
    for (var i = 1; i <= texto.length; i++) {
      t.testTextInput.enterText(texto.substring(0, i));
      await t.pump(Duration(milliseconds: ms));
    }
    await esperar(t, 0.5);
    if (cerrar) {
      cerrarTeclado();
      await esperar(t, 0.8);
    }
  }

  ScrollPosition posicion(WidgetTester t, Finder lista) => t
      .state<ScrollableState>(find.descendant(of: lista, matching: find.byType(Scrollable)).first)
      .position;

  Future<void> deslizar(WidgetTester t, Finder lista, double dy, {double segundos = 1.2}) async {
    final rect = t.getRect(lista.first);
    final maximo = rect.height - 150;
    if (dy.abs() > maximo) {
      await deslizar(t, lista, dy.sign * maximo, segundos: segundos * 0.6);
      await esperar(t, 0.25);
      return deslizar(t, lista, dy - dy.sign * maximo, segundos: segundos * 0.6);
    }
    final x = rect.right - 6;
    final y = dy < 0 ? rect.bottom - 75 : rect.top + 75;
    final gesto = nuevoGesto();
    final reloj = Stopwatch()..start();
    await gesto.down(Offset(x, y), timeStamp: reloj.elapsed);
    var hecho = 0.0;
    final total = segundos * 1e6;
    while (true) {
      await t.pump(const Duration(milliseconds: 8));
      final f = math.min(1.0, reloj.elapsedMicroseconds / total);
      final objetivo = dy * Curves.easeOutCubic.transform(f);
      await gesto.moveBy(Offset(0, objetivo - hecho), timeStamp: reloj.elapsed);
      hecho = objetivo;
      if (f >= 1) break;
    }
    await t.pump(const Duration(milliseconds: 30));
    await gesto.up(timeStamp: reloj.elapsed);
    await esperar(t, 0.6);
  }

  Future<void> alFinal(WidgetTester t, Finder lista, {double segundos = 1.4}) async {
    for (var i = 0; i < 3; i++) {
      final pos = posicion(t, lista);
      final falta = pos.maxScrollExtent - pos.pixels;
      if (falta < 2) return;
      await deslizar(t, lista, -(falta + 40), segundos: segundos);
    }
  }

  Future<void> irA(WidgetTester t, String opcion) async {
    await tocar(t, find.byTooltip(menuDrawer), despues: 1.0);
    await tocar(t, find.descendant(of: find.byType(Drawer), matching: find.text(opcion)),
        despues: 1.3);
  }

  Future<void> atras(WidgetTester t, {double despues = 1.0}) =>
      tocar(t, find.byTooltip('Atrás'), despues: despues);

  Finder campo(String etiqueta) => find.widgetWithText(TextFormField, etiqueta);

  Future<bool> servidorArriba() async {
    final cliente = http.Client();
    try {
      final r = await cliente
          .get(Uri.parse('$urlServidor/salud'))
          .timeout(const Duration(seconds: 2));
      return r.statusCode == 200;
    } catch (_) {
      return false;
    } finally {
      cliente.close();
    }
  }

  Future<void> esperarServidor(WidgetTester t, {required bool arriba, double segundos = 60}) async {
    final limite = DateTime.now().add(Duration(milliseconds: (segundos * 1000).round()));
    while (DateTime.now().isBefore(limite)) {
      if (await servidorArriba() == arriba) return;
      await esperar(t, 0.3);
    }
    fail('El servidor no quedó ${arriba ? 'encendido' : 'apagado'} a tiempo');
  }

  testWidgets('video 1: funcionamiento de Huellas 2.0', (t) async {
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
    final auth = AuthDemo();
    final deps = Dependencias(
      diario: repo,
      albumes: albumes,
      etiquetas: etiquetas,
      media: media,
      voz: VozDemo(),
      ubicacion: GpsConPausa(),
      auth: auth,
      preferencias: preferencias,
      api: api,
      sync: sync,
      bitacora: bitacora,
      exportacion: exportacion,
    );
    addTearDown(() => preferencias.guardarUrlServidor(urlServidor));

    await _prepararDatos(deps, baseDeDatos, media);

    Future<EntradaDiario> entradaLocal(String titulo) async =>
        (await repo.obtenerTodas()).firstWhere((e) => e.titulo == titulo);

    Future<void> escena(int n, Future<void> Function() cuerpo) async {
      marca('VIDEO_ESCENA_INICIO $n');
      await esperar(t, 1.2);
      await cuerpo();
      await esperar(t, 1.2);
      marca('VIDEO_ESCENA_FIN $n');
    }

    marca('VIDEO_PREPARADO');
    await t.pumpWidget(CapaDeToques(toques: toques, child: HuellasApp(dependencias: deps)));
    await esperarA(t, find.text('Tu diario es privado.'));
    await esperar(t, 1.5);

    await escena(1, () async {
      await esperar(t, 15.5);
    });

    await escena(2, () async {
      auth.permiso.complete();
      await esperarA(t, find.text('Zona arqueológica de Ek Balam'));
      await esperar(t, 3.6);
      await senalar(t, find.text('Ánimo: todos'), segundos: 1.6);
      await senalar(t, find.text('Álbum: todos'), segundos: 1.6);
      await esperar(t, 1.0);
      await tocar(t, find.byTooltip(menuDrawer), despues: 3.6);
    });

    await escena(3, () async {
      await tocar(t, find.descendant(of: find.byType(Drawer), matching: find.text('Ajustes')),
          despues: 1.4);
      await esperarA(t, campo('Alias'));
      expect(find.text(urlServidor), findsOneWidget);
      await esperar(t, 0.8);
      await senalar(t, campo('URL del servidor'), segundos: 1.8);
      await senalar(t, find.textContaining('Simulador: http://127.0.0.1:8000'), segundos: 1.8);
      await esperar(t, 0.4);
      await escribir(t, campo('Alias'), aliasDemo, ms: 120);
      await tocar(t, find.text('Guardar y registrar'), despues: 0.3);
      await esperarA(t, find.textContaining('Registrado como @$aliasDemo'));
      await esperarA(t, find.text('Listo: compartes como @$aliasDemo.'));
      await esperar(t, 2.8);
      await tocar(t, find.text('Probar conexión'), despues: 0.3);
      await esperarA(t, find.text('Conexión correcta'));
      expect(find.textContaining('Servidor: en línea'), findsOneWidget);
      await esperar(t, 3.4);
      await tocar(t, find.text('Aceptar'), despues: 0.8);
      await sinAvisos(t);
    });

    final hoy = DateTime.now();
    final ayer = hoy.subtract(const Duration(days: 1));
    await escena(4, () async {
      await irA(t, 'Mis entradas');
      await tocar(t, find.text('Nueva entrada'), despues: 1.3);
      await tocar(t, find.text('Guardar'), despues: 0.2);
      await esperarA(t, find.text('Ponle un título'));
      expect(find.text('Escribe o dicta algo'), findsOneWidget);
      await esperar(t, 1.5);
      await tocar(t, find.text('Agregar foto (cámara o galería)'), despues: 1.1);
      await tocar(t, find.text('Elegir de la galería'), despues: 1.4);
      await escribir(t, campo('Título del día'), tituloNueva, ms: 65, cerrar: false);
      await escribir(t, campo('¿Qué pasó hoy?'), textoNueva, ms: 27);
      await senalar(t, find.byTooltip('Dictar con el micrófono'), segundos: 1.5);
      await tocar(t, find.text('😄 Feliz'), despues: 1.0);
      for (var i = 0; i < 4; i++) {
        await tocar(t, find.byTooltip('Subir calificación'), despues: 0.45);
      }
      expect(find.widgetWithText(TextFormField, '9'), findsOneWidget);
      await esperar(t, 0.5);
      await tocar(t, find.byIcon(Icons.event_outlined), despues: 1.4);
      final calendario = find.byType(DatePickerDialog);
      if (ayer.month != hoy.month) {
        await tocar(t, find.byTooltip('Mes anterior'), despues: 1.0);
      } else {
        await senalar(t, find.descendant(of: calendario, matching: find.byIcon(Icons.chevron_right)));
      }
      await tocar(t, find.descendant(of: calendario, matching: find.text('${ayer.day}')).last,
          despues: 0.9);
      await tocar(t, find.text('Aceptar'), despues: 1.0);
    });

    await escena(5, () async {
      await tocar(t, find.text('Sin álbum'), despues: 1.0);
      await tocar(t, find.text('Nuevo álbum…').last, despues: 1.2);
      await escribir(t, campo('Nombre'), albumNuevo, ms: 75, cerrar: false);
      await escribir(t, campo('Descripción (opcional)'), descripcionAlbumNuevo, ms: 55);
      await tocar(t, find.text('Crear'), despues: 1.3);
      expect(find.text(albumNuevo), findsWidgets);
      for (final etiqueta in ['viaje', 'cenote']) {
        await escribir(t, campo('Agregar etiqueta'), etiqueta, ms: 90, cerrar: false);
        await tocar(t, find.byTooltip('Agregar etiqueta'), despues: 0.8);
      }
      cerrarTeclado();
      await esperar(t, 0.9);
      expect(find.text('#viaje'), findsOneWidget);
      expect(find.text('#cenote'), findsOneWidget);
      await tocar(t, find.widgetWithText(SwitchListTile, 'Compartir esta huella'), despues: 1.3);
      await tocar(t, find.text('Guardar'), despues: 0.1);
      await esperarA(t, find.text('Obteniendo tu ubicación GPS…'));
      await esperarA(t, find.text('Huella compartida'), segundos: 30);
      await esperar(t, 1.8);
      final tarjeta = find.widgetWithText(EntradaCard, tituloNueva);
      await senalar(t, find.descendant(of: tarjeta, matching: find.byIcon(Icons.cloud_done_outlined)));
      await sinAvisos(t);
      final nueva = await entradaLocal(tituloNueva);
      expect(nueva.estadoSync, EstadoSync.sincronizada);
      expect(nueva.calificacion, 9);
      expect(nueva.animo, EstadoAnimo.feliz);
      expect(nueva.tieneUbicacion, isTrue);
      debugPrint('VIDEO_DATO huella_nueva remoteId=${nueva.remoteId}');
    });

    await escena(6, () async {
      await tocar(t, find.text(tituloNueva), despues: 1.0);
      await esperarA(t, find.text('Otras personas pueden verla en Explorar.'));
      await esperar(t, 3.4);
      await senalar(t, find.text('Otras personas pueden verla en Explorar.'));
      await esperar(t, 0.4);
      await alFinal(t, find.byType(CustomScrollView), segundos: 1.4);
      await esperarA(t, find.text('Abrir en Google Maps'));
      await esperar(t, 3.0);
      await senalar(t, find.text('Abrir en Google Maps'));
    });

    await escena(7, () async {
      await atras(t);
      await irA(t, 'Álbumes');
      await esperarA(t, find.text(albumNuevo));
      expect(find.byType(AlbumTarjeta), findsNWidgets(4));
      await esperar(t, 1.8);
      await tocar(t, find.text(albumViaje), despues: 0.4);
      await esperarA(t, find.text('Puente de noviembre'));
      await esperar(t, 2.4);
      await atras(t, despues: 1.0);
      final tarjetaViaje = find.widgetWithText(AlbumTarjeta, albumViaje);
      await tocar(t, find.descendant(of: tarjetaViaje, matching: find.byTooltip('Opciones del álbum')),
          despues: 0.9);
      await tocar(t, find.text('Eliminar álbum'), despues: 0.3);
      await esperarA(t, find.textContaining('¿Eliminar el álbum'));
      await esperar(t, 2.6);
      await tocar(t, find.text('Cancelar'), despues: 0.6);
    });

    await escena(8, () async {
      await irA(t, 'Explorar');
      await esperarA(t, find.text(tituloNueva));
      await esperar(t, 2.2);
      final tarjetaNueva = find.ancestor(of: find.text(tituloNueva), matching: find.byType(Card)).first;
      await senalar(t, find.descendant(of: tarjetaNueva, matching: find.text('Tuya')), segundos: 1.6);
      final cuadricula = find.byType(CustomScrollView);
      await alFinal(t, cuadricula, segundos: 1.6);
      await esperar(t, 1.2);
      await deslizar(t, cuadricula, posicion(t, cuadricula).pixels, segundos: 1.4);
      await esperar(t, 0.8);
      await tocar(t, find.text('😄 Feliz'), despues: 0.2);
      await esperarQueSeVaya(t, find.text('Tarde de lluvia en Izamal'));
      await esperarA(t, find.text('Flamencos en Celestún'));
      await esperar(t, 2.2);
      await tocar(t, find.text('Todas'), despues: 0.2);
      await esperarA(t, find.text('Tarde de lluvia en Izamal'));
      await esperar(t, 1.6);
      await alFinal(t, cuadricula, segundos: 1.4);
      await esperar(t, 0.6);
      await tocar(t, find.text(tituloAjena), despues: 0.4);
      await esperarA(t, find.text('Ubicación aproximada'));
      await esperar(t, 2.6);
      expect(find.descendant(of: find.byType(ListView), matching: find.text('@rodrigo')),
          findsOneWidget);
      await alFinal(t, find.byType(ListView), segundos: 1.3);
      await esperar(t, 2.6);
      await senalar(t, find.textContaining('Se comparte redondeada'), segundos: 1.6);
    });

    await escena(9, () async {
      await atras(t, despues: 2.6);
      marca('VIDEO_ACCION apagar_servidor');
      await esperarServidor(t, arriba: false);
      marca('VIDEO_MARCA servidor_apagado');
      await esperar(t, 1.0);
      await tocar(t, find.byTooltip('Actualizar'), despues: 0.2);
      await esperarA(t, find.text('No se pudo conectar con el servidor'));
      expect(find.text('No hay conexión con el servidor. Revisa tu Wi-Fi y la URL en Ajustes.'),
          findsOneWidget);
      await esperar(t, 2.6);
      await senalar(t, find.text('Reintentar'));
      await senalar(t, find.text('Revisar ajustes'));
      await esperar(t, 0.8);
    });

    await escena(10, () async {
      await irA(t, 'Mis entradas');
      await tocar(t, find.text('Nueva entrada'), despues: 1.3);
      await escribir(t, campo('Título del día'), tituloSinConexion, ms: 55, cerrar: false);
      await escribir(t, campo('¿Qué pasó hoy?'), textoSinConexion, ms: 30);
      await tocar(t, find.widgetWithText(SwitchListTile, 'Compartir esta huella'), despues: 1.1);
      await tocar(t, find.text('Guardar'), despues: 0.1);
      await esperarA(t, find.text('Sin conexión: se guardó y se enviará después.'), segundos: 30);
      await esperarA(t, find.byTooltip('Reintentar envíos'));
      expect((await entradaLocal(tituloSinConexion)).intentosSync, 1);
      await esperar(t, 1.8);
      await senalar(t, find.byTooltip('Reintentar envíos'), segundos: 1.5);
      for (final intentos in [2, 3]) {
        await tocar(t, find.byTooltip('Reintentar envíos'), despues: 0.2);
        final limite = DateTime.now().add(const Duration(seconds: 20));
        while ((await entradaLocal(tituloSinConexion)).intentosSync < intentos) {
          if (DateTime.now().isAfter(limite)) fail('No se contó el intento $intentos');
          await esperar(t, 0.1);
        }
        await esperarA(t, find.byTooltip('Reintentar envíos'));
        await esperarA(t, find.text('No se pudo enviar: sin conexión con el servidor'));
        await esperar(t, 2.0);
      }
      final enError = await entradaLocal(tituloSinConexion);
      expect(enError.estadoSync, EstadoSync.error);
      final tarjeta = find.widgetWithText(EntradaCard, tituloSinConexion);
      await senalar(t, find.descendant(of: tarjeta, matching: find.byIcon(Icons.cloud_off_outlined)),
          segundos: 1.6);
    });

    await escena(11, () async {
      marca('VIDEO_ACCION prender_servidor');
      await esperarServidor(t, arriba: true, segundos: 90);
      marca('VIDEO_MARCA servidor_listo');
      await esperar(t, 1.2);
      await tocar(t, find.byTooltip('Reintentar envíos'), despues: 0.2);
      await esperarA(t, find.text('Se envió 1 huella'), segundos: 30);
      await esperar(t, 2.0);
      final tarjeta = find.widgetWithText(EntradaCard, tituloSinConexion);
      await senalar(t, find.descendant(of: tarjeta, matching: find.byIcon(Icons.cloud_done_outlined)));
      expect((await entradaLocal(tituloSinConexion)).estadoSync, EstadoSync.sincronizada);
      await irA(t, 'Ajustes');
      await alFinal(t, find.byType(ListView).first, segundos: 1.4);
      await esperar(t, 0.5);
      await tocar(t, find.text('Bitácora de sincronización'), despues: 0.4);
      await esperarA(t, find.textContaining('sync_log.txt'));
      await esperar(t, 2.6);
      await senalar(t, find.textContaining('ERROR: intento 3'), segundos: 1.6);
      await senalar(t, find.textContaining('OK: id remoto').first, segundos: 1.6);
      await esperar(t, 1.0);
    });

    await escena(12, () async {
      await atras(t, despues: 1.0);
      marca('VIDEO_MARCA exportar_csv');
      await tocar(t, find.text('Exportar a CSV'), despues: 0.2);
      await esperarA(t, find.textContaining('.csv'));
      await esperar(t, 2.6);
      await tocar(t, find.text('Exportar a JSON'), despues: 0.2);
      await esperarA(t, find.textContaining('.json'));
      await esperar(t, 2.6);
      await irA(t, 'Mapa de recuerdos');
      await esperarA(t, find.textContaining('recuerdos en el mapa'));
      await esperar(t, 3.2);
      await senalar(t, find.textContaining('recuerdos en el mapa'), segundos: 1.6);
      await esperar(t, 0.8);
    });

    await irA(t, 'Ajustes');
    await alFinal(t, find.byType(ListView).first, segundos: 1.2);
    await sinAvisos(t);
    exportacion.hojaReal = true;
    marca('VIDEO_TRAMO_INICIO hoja');
    await esperar(t, 1.2);
    await tocar(t, find.text('Exportar a CSV'), despues: 4.5);
    marca('VIDEO_TRAMO_FIN hoja');
    await esperar(t, 0.5);
    debugPrint('VIDEO_TERMINADO');
  });
}

Future<void> _prepararDatos(Dependencias deps, DiarioDatabase baseDeDatos, MediaDemo media) async {
  final repo = deps.diario;
  final preferencias = deps.preferencias;
  final api = deps.api;
  await preferencias.guardarUrlServidor(urlServidor);
  final usuario = await api.registrarUsuario(aliasDemo);
  await preferencias.guardarAlias(usuario.alias);
  await preferencias.guardarUsuarioId(usuario.id);

  for (final e in await repo.obtenerTodas()) {
    if (e.remoteId != null) {
      final borrada = await deps.sync.eliminarDelServidor(e);
      debugPrint('Preparación: huella ${e.remoteId} «${e.titulo}» borrada del servidor: $borrada');
    }
    await repo.eliminar(e);
  }
  final pagina = await api.listarHuellas(limite: 50, usuarioId: usuario.id);
  for (final h in pagina.huellas) {
    if (h.titulo == tituloNueva || h.titulo == tituloSinConexion) {
      await api.borrarHuella(h.id, usuario.id);
      debugPrint('Preparación: huella ${h.id} «${h.titulo}» borrada del servidor');
    }
  }
  for (final album in await deps.albumes.obtenerTodos()) {
    await deps.albumes.eliminar(album.id!);
  }
  final db = await baseDeDatos.database;
  await db.delete(DiarioDatabase.tablaEtiquetas);
  await deps.bitacora.limpiar();
  final exportaciones =
      Directory(p.join((await getApplicationDocumentsDirectory()).path, 'exportaciones'));
  if (await exportaciones.exists()) await exportaciones.delete(recursive: true);

  await _sembrarRecuerdos(deps, media);

  final prefs = await SharedPreferences.getInstance();
  await prefs.remove('alias');
  await prefs.remove('usuario_id');
  debugPrint('Preparación lista: ${(await repo.obtenerTodas()).length} entradas, '
      '${(await deps.albumes.obtenerTodos()).length} álbumes');
}

Future<void> _sembrarRecuerdos(Dependencias deps, MediaDemo media) async {
  final viaje = await deps.albumes.crear(albumViaje, descripcion: 'Puente de noviembre');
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
      fecha: hace(1, 8, 40),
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
