import 'dart:io';

import 'dart:ui' show Rect;

import 'package:huellas/core/dependencias.dart';
import 'package:huellas/core/errors/app_exception.dart';
import 'package:huellas/data/datasources/diario_database.dart';
import 'package:huellas/domain/models/album.dart';
import 'package:huellas/domain/models/entrada_diario.dart';
import 'package:huellas/domain/models/etiqueta.dart';
import 'package:huellas/domain/models/huella_compartida.dart';
import 'package:huellas/domain/reglas/reglas_negocio.dart';
import 'package:huellas/domain/repositories/album_repository.dart';
import 'package:huellas/domain/repositories/diario_repository.dart';
import 'package:huellas/domain/repositories/etiqueta_repository.dart';
import 'package:huellas/services/api_service.dart';
import 'package:huellas/services/auth_service.dart';
import 'package:huellas/services/bitacora_service.dart';
import 'package:huellas/services/export_service.dart';
import 'package:huellas/services/location_service.dart';
import 'package:huellas/services/media_service.dart';
import 'package:huellas/services/preferencias_service.dart';
import 'package:huellas/services/speech_service.dart';
import 'package:huellas/services/sync_service.dart';
import 'package:path/path.dart' as p;
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'package:uuid/uuid.dart';

/// Dobles de prueba (versiones falsas de los servicios) y utilidades
/// compartidas por las pruebas.

/// Abre una base SQLite nueva en un archivo temporal de la Mac, usando
/// sqflite_common_ffi en lugar del plugin del teléfono.
DiarioDatabase baseDePrueba(Directory carpeta, [String nombre = 'huellas.db']) {
  sqfliteFfiInit();
  return DiarioDatabase(fabrica: databaseFactoryFfi, ruta: p.join(carpeta.path, nombre));
}

/// Entrada válida con valores por omisión; se cambian sólo los que importan.
EntradaDiario entradaDePrueba({
  String titulo = 'Día de playa',
  DateTime? fecha,
  String? foto,
  double? latitud,
  double? longitud,
  EstadoAnimo animo = EstadoAnimo.neutral,
  bool compartida = false,
  int? albumId,
  EstadoSync? estadoSync,
  int intentosSync = 0,
  int? remoteId,
}) =>
    EntradaDiario(
      uuid: const Uuid().v4(),
      titulo: titulo,
      contenido: 'Texto de prueba',
      fecha: fecha ?? DateTime(2026, 11, 20, 18, 30),
      foto: foto,
      latitud: latitud,
      longitud: longitud,
      animo: animo,
      calificacion: 8,
      compartida: compartida,
      albumId: albumId,
      estadoSync: estadoSync ?? (compartida ? EstadoSync.pendiente : EstadoSync.local),
      intentosSync: intentosSync,
      remoteId: remoteId,
    );

/// Cámara/galería falsa: no abre nada, sólo anota lo que se le pide.
class MediaFalsa implements MediaService {
  final borradas = <String>[];
  final preparadas = <String>[];
  Directory? carpetaTemporal;

  @override
  Future<String?> tomarFoto(OrigenFoto origen) async => null;

  @override
  Future<File> archivoDe(String nombre) async => File(nombre);

  @override
  Future<void> borrarFoto(String nombre) async => borradas.add(nombre);

  @override
  Future<File> prepararParaSubir(String nombre) async {
    preparadas.add(nombre);
    final carpeta = carpetaTemporal ?? Directory.systemTemp.createTempSync('huellas_media');
    return File(p.join(carpeta.path, 'subir_$nombre.jpg'))..writeAsBytesSync([1, 2, 3]);
  }
}

/// SharedPreferences falso en memoria.
class PreferenciasFalsas implements PreferenciasService {
  PreferenciasFalsas({this.url = 'http://127.0.0.1:8000', this.aliasGuardado, this.id});

  String url;
  String? aliasGuardado;
  int? id;

  @override
  Future<String> urlServidor() async => url;
  @override
  Future<void> guardarUrlServidor(String url) async => this.url = url;
  @override
  Future<String?> alias() async => aliasGuardado;
  @override
  Future<void> guardarAlias(String alias) async => aliasGuardado = alias;
  @override
  Future<int?> usuarioId() async => id;
  @override
  Future<void> guardarUsuarioId(int? id) async => this.id = id;
}

/// Bitácora falsa: guarda las anotaciones en una lista.
class BitacoraFalsa implements BitacoraService {
  final anotaciones = <({String accion, String uuid, String resultado, String detalle})>[];

  @override
  Future<void> registrar({
    required String accion,
    required String uuid,
    required String titulo,
    required String resultado,
    String detalle = '',
  }) async =>
      anotaciones.add((accion: accion, uuid: uuid, resultado: resultado, detalle: detalle));

  @override
  Future<List<String>> leer() async => [for (final a in anotaciones) '${a.accion} ${a.resultado}'];

  @override
  Future<void> limpiar() async => anotaciones.clear();
}

/// Servicio web falso: responde como el servidor real o falla a propósito.
class ApiFalsa implements ApiService {
  /// Si no es null, todas las llamadas lanzan este error (p. ej. sin conexión).
  AppException? fallarCon;

  /// Si no es null, sólo registrarHuella lanza este error una vez.
  AppException? fallarRegistroUnaVez;

  final huellasRegistradas = <EntradaDiario>[];
  final fotosSubidas = <int>[];
  final borradas = <int>[];
  final aliasRegistrados = <String>[];
  int _siguienteId = 100;

  /// Huellas que "tiene" el servidor para Explorar (GET /huellas).
  final huellasServidor = <HuellaCompartida>[];

  /// Cuántas veces se llamó a listarHuellas (para revisar "Reintentar").
  int llamadasListar = 0;

  void _quizaFallar() {
    if (fallarCon != null) throw fallarCon!;
  }

  @override
  Future<SaludServidor> salud({String? url}) async {
    _quizaFallar();
    return const SaludServidor(estado: 'ok', baseDeDatos: 'ok', version: '1.0');
  }

  @override
  Future<({int id, String alias})> registrarUsuario(String alias) async {
    _quizaFallar();
    aliasRegistrados.add(alias);
    return (id: 7, alias: alias);
  }

  @override
  Future<HuellaCompartida> registrarHuella(EntradaDiario entrada, int usuarioId) async {
    _quizaFallar();
    if (fallarRegistroUnaVez != null) {
      final error = fallarRegistroUnaVez!;
      fallarRegistroUnaVez = null;
      throw error;
    }
    huellasRegistradas.add(entrada);
    return _huella(_siguienteId++, entrada, usuarioId);
  }

  @override
  Future<HuellaCompartida> subirFoto(int remoteId, File foto, int usuarioId) async {
    _quizaFallar();
    fotosSubidas.add(remoteId);
    return _huella(remoteId, huellasRegistradas.last, usuarioId, fotoUrl: 'http://x/fotos/a.jpg');
  }

  @override
  Future<PaginaHuellas> listarHuellas({
    int limite = 20,
    int desplazamiento = 0,
    EstadoAnimo? animo,
    int? usuarioId,
  }) async {
    llamadasListar++;
    _quizaFallar();
    final filtradas = [
      for (final h in huellasServidor)
        if (animo == null || h.animo == animo) h,
    ];
    return PaginaHuellas(
      total: filtradas.length,
      limite: limite,
      desplazamiento: desplazamiento,
      huellas: filtradas.skip(desplazamiento).take(limite).toList(),
    );
  }

  @override
  Future<HuellaCompartida> obtenerHuella(int id) async {
    _quizaFallar();
    throw const ServidorException('No existe la huella', codigoHttp: 404);
  }

  @override
  Future<void> borrarHuella(int id, int usuarioId) async {
    _quizaFallar();
    borradas.add(id);
  }

  HuellaCompartida _huella(int id, EntradaDiario e, int usuarioId, {String? fotoUrl}) =>
      HuellaCompartida(
        id: id,
        uuidCliente: e.uuid,
        usuarioId: usuarioId,
        alias: 'diego',
        titulo: e.titulo,
        contenido: e.contenido,
        fecha: e.fecha,
        latitud: e.latitud,
        longitud: e.longitud,
        animo: e.animo,
        calificacion: e.calificacion,
        creadoEn: DateTime(2026, 11, 29),
        fotoUrl: fotoUrl,
      );
}

/// Servicio web que, al registrar una huella, falla con un error que NO es
/// AppException (como la HandshakeException de escribir https:// para un
/// servidor que sólo habla HTTP). Sirve para revisar que la app no se atore.
class ApiQueRevienta extends ApiFalsa {
  @override
  Future<HuellaCompartida> registrarHuella(EntradaDiario entrada, int usuarioId) async =>
      throw const HandshakeException('WRONG_VERSION_NUMBER');
}

/// Huella del servidor con valores por omisión (para Explorar).
HuellaCompartida huellaDePrueba({
  int id = 1,
  String titulo = 'Atardecer en Progreso',
  int usuarioId = 3,
  String alias = 'enrique',
  EstadoAnimo animo = EstadoAnimo.feliz,
}) =>
    HuellaCompartida(
      id: id,
      uuidCliente: const Uuid().v4(),
      usuarioId: usuarioId,
      alias: alias,
      titulo: titulo,
      contenido: 'El cielo se puso naranja.',
      fecha: DateTime(2026, 11, 25, 18, 10),
      latitud: 21.283,
      longitud: -89.664,
      animo: animo,
      calificacion: 9,
      creadoEn: DateTime(2026, 11, 26),
    );

// ---------------------------------------------------------------------------
// Dobles en memoria para las pruebas de pantallas (sin SQLite ni plugins).
// ---------------------------------------------------------------------------

/// Etiquetas en una lista; no se repiten sin distinguir mayúsculas (RN10).
class EtiquetasEnMemoria implements EtiquetaRepository {
  final etiquetas = <Etiqueta>[];

  @override
  Future<List<Etiqueta>> obtenerTodas() async => [...etiquetas];

  @override
  Future<Etiqueta> crearOObtener(String nombre) async {
    final limpio = nombre.trim();
    for (final e in etiquetas) {
      if (normalizarNombre(e.nombre) == normalizarNombre(limpio)) return e;
    }
    final nueva = Etiqueta(id: etiquetas.length + 1, nombre: limpio);
    etiquetas.add(nueva);
    return nueva;
  }
}

/// Entradas del diario en una lista.
class DiarioEnMemoria implements DiarioRepository {
  DiarioEnMemoria([EtiquetasEnMemoria? etiquetas]) : _etiquetas = etiquetas ?? EtiquetasEnMemoria();

  final EtiquetasEnMemoria _etiquetas;
  final entradas = <EntradaDiario>[];
  int _siguienteId = 1;

  @override
  Future<List<EntradaDiario>> obtenerTodas({EstadoAnimo? animo, int? albumId}) async => [
        for (final e in entradas)
          if ((animo == null || e.animo == animo) && (albumId == null || e.albumId == albumId)) e,
      ]..sort((a, b) => b.fecha.compareTo(a.fecha));

  @override
  Future<EntradaDiario?> obtenerPorId(int id) async =>
      entradas.where((e) => e.id == id).firstOrNull;

  @override
  Future<EntradaDiario> guardar(EntradaDiario entrada, {List<int>? etiquetaIds}) async {
    final anterior = entradas.where((e) => e.id == entrada.id).firstOrNull;
    final guardada = entrada.copyWith(
      id: entrada.id ?? _siguienteId++,
      // Sin lista se conservan las etiquetas que ya tenía (como en SQLite).
      etiquetas: etiquetaIds == null
          ? (anterior?.etiquetas ?? const [])
          : [
              for (final e in _etiquetas.etiquetas)
                if (etiquetaIds.contains(e.id)) e,
            ],
    );
    entradas
      ..removeWhere((e) => e.id == guardada.id)
      ..add(guardada);
    return guardada;
  }

  @override
  Future<void> eliminar(EntradaDiario entrada) async =>
      entradas.removeWhere((e) => e.id == entrada.id);

  @override
  Future<List<EntradaDiario>> pendientesDeSincronizar({bool incluirErrores = false}) async => [
        for (final e in entradas)
          if (e.compartida &&
              (e.estadoSync == EstadoSync.pendiente ||
                  (incluirErrores && e.estadoSync == EstadoSync.error)))
            e,
      ];

  @override
  Future<void> actualizarSync(int id,
      {required EstadoSync estado, int? remoteId, required int intentos}) async {
    final i = entradas.indexWhere((e) => e.id == id);
    if (i == -1) return;
    entradas[i] = entradas[i].copyWith(estadoSync: estado, remoteId: remoteId, intentosSync: intentos);
  }

  @override
  Future<List<EntradaDiario>> entradasConFotoDeAlbum(int albumId) async => [
        for (final e in entradas)
          if (e.albumId == albumId && e.tieneFoto) e,
      ];

  @override
  Future<void> dejarDeCompartir(String uuid) async {
    final i = entradas.indexWhere((e) => e.uuid == uuid);
    if (i == -1) return;
    entradas[i] = entradas[i].copyWith(compartida: false, estadoSync: EstadoSync.local, intentosSync: 0);
  }
}

/// Álbumes en una lista; el nombre no se repite sin distinguir mayúsculas.
class AlbumesEnMemoria implements AlbumRepository {
  final albumes = <Album>[];

  @override
  Future<List<AlbumResumen>> obtenerResumenes() async =>
      [for (final a in albumes) AlbumResumen(album: a, cantidad: 0)];

  @override
  Future<List<Album>> obtenerTodos() async => [...albumes];

  @override
  Future<Album> crear(String nombre, {String? descripcion}) async {
    if (albumes.any((a) => normalizarNombre(a.nombre) == normalizarNombre(nombre))) {
      throw AppException('Ya tienes un álbum llamado "${nombre.trim()}".');
    }
    final album = Album(
        id: albumes.length + 1, nombre: nombre.trim(), descripcion: descripcion, creadoEn: DateTime(2026));
    albumes.add(album);
    return album;
  }

  @override
  Future<void> eliminar(int id) async => albumes.removeWhere((a) => a.id == id);
}

/// Micrófono falso: nunca escucha.
class VozFalsa implements SpeechService {
  @override
  bool get escuchando => false;

  @override
  Future<void> iniciar({
    required void Function(String texto, bool esFinal) alTexto,
    required void Function() alTerminar,
    void Function(double nivel)? alNivel,
  }) async {}

  @override
  Future<void> detener() async {}
}

/// GPS falso: siempre está en Mérida (o falla si se pide).
class UbicacionFalsa implements LocationService {
  AppException? fallarCon;

  @override
  Future<Ubicacion> obtenerActual() async {
    if (fallarCon != null) throw fallarCon!;
    return const Ubicacion(21.04467, -89.64231, 5);
  }

  @override
  Future<void> abrirEnGoogleMaps(double latitud, double longitud) async {}
}

/// Face ID falso: disponible y siempre acepta.
class AuthFalsa implements AuthService {
  bool activo = false;

  @override
  Future<bool> autenticar() async => true;
  @override
  Future<bool> bloqueoActivado() async => activo;
  @override
  Future<void> cambiarBloqueo(bool activado) async => activo = activado;
  @override
  Future<bool> disponible() async => true;
}

/// Exportación falsa: no escribe archivos ni abre la hoja de compartir.
class ExportFalso implements ExportService {
  final compartidos = <File>[];

  @override
  Future<File> exportarCsv(List<EntradaDiario> entradas, {List<Album> albumes = const []}) async =>
      File('huellas.csv');

  @override
  Future<File> exportarJson(List<EntradaDiario> entradas, {List<Album> albumes = const []}) async =>
      File('huellas.json');

  @override
  Future<void> compartirArchivo(File archivo, {Rect? origen}) async => compartidos.add(archivo);
}

/// Arma unas [Dependencias] completas con dobles en memoria. Se pasan sólo
/// los dobles que la prueba quiere revisar; los demás se crean aquí.
Dependencias dependenciasDePrueba({
  DiarioRepository? diario,
  AlbumRepository? albumes,
  EtiquetaRepository? etiquetas,
  ApiService? api,
  PreferenciasService? preferencias,
  LocationService? ubicacion,
  BitacoraService? bitacora,
  MediaService? media,
}) {
  final etiquetasUsadas = etiquetas ?? EtiquetasEnMemoria();
  final diarioUsado = diario ??
      DiarioEnMemoria(etiquetasUsadas is EtiquetasEnMemoria ? etiquetasUsadas : null);
  final apiUsada = api ?? ApiFalsa();
  final preferenciasUsadas = preferencias ?? PreferenciasFalsas();
  final bitacoraUsada = bitacora ?? BitacoraFalsa();
  final mediaUsada = media ?? MediaFalsa();
  return Dependencias(
    diario: diarioUsado,
    albumes: albumes ?? AlbumesEnMemoria(),
    etiquetas: etiquetasUsadas,
    media: mediaUsada,
    voz: VozFalsa(),
    ubicacion: ubicacion ?? UbicacionFalsa(),
    auth: AuthFalsa(),
    preferencias: preferenciasUsadas,
    api: apiUsada,
    sync: SyncServiceApi(diarioUsado, apiUsada, preferenciasUsadas, bitacoraUsada, mediaUsada),
    bitacora: bitacoraUsada,
    exportacion: ExportFalso(),
  );
}
