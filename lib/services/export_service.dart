import 'dart:convert';
import 'dart:io';
import 'dart:ui' show Rect;

import 'package:intl/intl.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:share_plus/share_plus.dart';

import '../core/errors/app_exception.dart';
import '../domain/models/album.dart';
import '../domain/models/entrada_diario.dart';

/// Exportación del diario a archivos planos (RF11) y hoja de compartir de iOS.
abstract interface class ExportService {
  /// Escribe `<Documentos>/exportaciones/huellas_AAAAMMDD.csv` y lo devuelve.
  /// [albumes] sirve para escribir el nombre del álbum en lugar de su id.
  Future<File> exportarCsv(List<EntradaDiario> entradas, {List<Album> albumes = const []});

  /// Escribe `<Documentos>/exportaciones/huellas_AAAAMMDD.json` y lo devuelve.
  Future<File> exportarJson(List<EntradaDiario> entradas, {List<Album> albumes = const []});

  /// Abre la hoja de compartir (AirDrop, correo, Archivos…) con el archivo.
  /// En iPad la hoja sale como globo y [origen] indica de qué parte de la
  /// pantalla sale; en iPhone se ignora.
  Future<void> compartirArchivo(File archivo, {Rect? origen});
}

class ExportServiceArchivos implements ExportService {
  /// [carpeta] sólo se cambia en las pruebas; en la app es Documentos.
  ExportServiceArchivos({Future<Directory> Function()? carpeta})
      : _carpeta = carpeta ?? getApplicationDocumentsDirectory;

  final Future<Directory> Function() _carpeta;

  /// Columnas del CSV, en orden.
  static const encabezadosCsv = [
    'id', 'uuid', 'fecha', 'titulo', 'contenido', 'animo', 'calificacion',
    'album', 'etiquetas', 'latitud', 'longitud', 'foto', 'dictado',
    'compartida', 'estado_sync',
  ];

  @override
  Future<File> exportarCsv(List<EntradaDiario> entradas, {List<Album> albumes = const []}) =>
      _escribir('csv', generarCsv(entradas, albumes: albumes));

  @override
  Future<File> exportarJson(List<EntradaDiario> entradas, {List<Album> albumes = const []}) =>
      _escribir('json', generarJson(entradas, albumes: albumes));

  @override
  Future<void> compartirArchivo(File archivo, {Rect? origen}) async {
    try {
      await SharePlus.instance.share(ShareParams(
        files: [XFile(archivo.path)],
        subject: 'Mi diario Huellas',
        sharePositionOrigin: origen,
      ));
    } catch (e) {
      throw AppException('No se pudo abrir la hoja para compartir el archivo.', e);
    }
  }

  // -------------------------------------------------------------------------
  // Generación del contenido (funciones puras, se prueban sin archivos).
  // -------------------------------------------------------------------------

  /// CSV con encabezado. Líneas separadas con CRLF y una marca BOM al inicio
  /// para que Excel reconozca los acentos (UTF-8).
  static String generarCsv(List<EntradaDiario> entradas, {List<Album> albumes = const []}) {
    final nombres = _nombresDeAlbum(albumes);
    final lineas = <String>[encabezadosCsv.join(',')];
    for (final e in entradas) {
      final campos = [
        '${e.id ?? ''}',
        e.uuid,
        e.fecha.toIso8601String(),
        e.titulo,
        e.contenido,
        e.animo.name,
        '${e.calificacion}',
        nombres[e.albumId] ?? '',
        e.etiquetas.map((t) => t.nombre).join('; '),
        '${e.latitud ?? ''}',
        '${e.longitud ?? ''}',
        e.foto ?? '',
        e.dictado ? 'sí' : 'no',
        e.compartida ? 'sí' : 'no',
        e.estadoSync.name,
      ];
      lineas.add(campos.map(campoCsv).join(','));
    }
    // Marca BOM al inicio: así Excel reconoce el archivo como UTF-8 y los
    // acentos se ven bien.
    const bom = '\uFEFF';
    return '$bom${lineas.join('\r\n')}\r\n';
  }

  /// Escapa un campo según el estándar CSV (RFC 4180): si trae coma, comillas
  /// o saltos de línea se encierra entre comillas y las comillas se duplican.
  static String campoCsv(String valor) {
    final necesitaComillas = valor.contains(RegExp(r'[",\r\n]'));
    if (!necesitaComillas) return valor;
    return '"${valor.replaceAll('"', '""')}"';
  }

  /// JSON legible (con sangría): una lista de objetos, uno por entrada, con el
  /// nombre del álbum y las etiquetas.
  static String generarJson(List<EntradaDiario> entradas, {List<Album> albumes = const []}) {
    final nombres = _nombresDeAlbum(albumes);
    final lista = [
      for (final e in entradas)
        {
          'id': e.id,
          'uuid': e.uuid,
          'fecha': e.fecha.toIso8601String(),
          'titulo': e.titulo,
          'contenido': e.contenido,
          'animo': e.animo.name,
          'calificacion': e.calificacion,
          'album': nombres[e.albumId],
          'etiquetas': [for (final t in e.etiquetas) t.nombre],
          'latitud': e.latitud,
          'longitud': e.longitud,
          'precision_m': e.precision,
          'foto': e.foto,
          'dictado': e.dictado,
          'compartida': e.compartida,
          'estado_sync': e.estadoSync.name,
        },
    ];
    return const JsonEncoder.withIndent('  ').convert(lista);
  }

  static Map<int?, String> _nombresDeAlbum(List<Album> albumes) =>
      {for (final a in albumes) a.id: a.nombre};

  /// Guarda el texto en `<Documentos>/exportaciones/huellas_AAAAMMDD.<extension>`.
  Future<File> _escribir(String extension, String contenido) async {
    try {
      final carpeta = Directory(p.join((await _carpeta()).path, 'exportaciones'));
      await carpeta.create(recursive: true);
      final fecha = DateFormat('yyyyMMdd').format(DateTime.now());
      final archivo = File(p.join(carpeta.path, 'huellas_$fecha.$extension'));
      return await archivo.writeAsString(contenido, encoding: utf8, flush: true);
    } on FileSystemException catch (e) {
      throw AppException('No se pudo guardar el archivo de exportación.', e);
    }
  }
}
