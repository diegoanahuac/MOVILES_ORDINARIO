// Exporta el diario a CSV y JSON y abre la hoja de compartir de iOS con el archivo.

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

abstract interface class ExportService {
  Future<File> exportarCsv(List<EntradaDiario> entradas, {List<Album> albumes = const []});

  Future<File> exportarJson(List<EntradaDiario> entradas, {List<Album> albumes = const []});

  Future<void> compartirArchivo(File archivo, {Rect? origen});
}

class ExportServiceArchivos implements ExportService {
  ExportServiceArchivos({Future<Directory> Function()? carpeta})
      : _carpeta = carpeta ?? getApplicationDocumentsDirectory;

  final Future<Directory> Function() _carpeta;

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
    const bom = '\uFEFF';
    return '$bom${lineas.join('\r\n')}\r\n';
  }

  static String campoCsv(String valor) {
    final necesitaComillas = valor.contains(RegExp(r'[",\r\n]'));
    if (!necesitaComillas) return valor;
    return '"${valor.replaceAll('"', '""')}"';
  }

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
