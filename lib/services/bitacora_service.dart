import 'dart:io';

import 'package:intl/intl.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

import '../core/errors/app_exception.dart';

/// Acciones que se anotan en la bitácora.
abstract final class AccionBitacora {
  static const enviar = 'ENVIAR';
  static const borrar = 'BORRAR';
}

/// Resultados que se anotan en la bitácora.
abstract final class ResultadoBitacora {
  static const ok = 'OK';
  static const pendiente = 'PENDIENTE';
  static const error = 'ERROR';
}

/// Bitácora de sincronización (RF12): archivo de texto plano
/// `<Documentos>/sync_log.txt` con una línea por cada intento de envío o de
/// borrado en el servidor.
abstract interface class BitacoraService {
  /// Agrega una línea con el formato
  /// `AAAA-MM-DD HH:MM:SS | ACCION | uuid | «título» | RESULTADO detalle`.
  Future<void> registrar({
    required String accion,
    required String uuid,
    required String titulo,
    required String resultado,
    String detalle = '',
  });

  /// Líneas del archivo, de la más reciente a la más antigua.
  Future<List<String>> leer();

  /// Borra el contenido de la bitácora.
  Future<void> limpiar();
}

class BitacoraServiceArchivo implements BitacoraService {
  /// [carpeta] sólo se cambia en las pruebas; en la app es la carpeta de
  /// Documentos.
  BitacoraServiceArchivo({Future<Directory> Function()? carpeta})
      : _carpeta = carpeta ?? getApplicationDocumentsDirectory;

  static const nombreArchivo = 'sync_log.txt';

  final Future<Directory> Function() _carpeta;

  Future<File> _archivo() async => File(p.join((await _carpeta()).path, nombreArchivo));

  /// Arma una línea de la bitácora. Es estática y pura para poder probarla.
  static String formatearLinea({
    required DateTime fecha,
    required String accion,
    required String uuid,
    required String titulo,
    required String resultado,
    String detalle = '',
  }) {
    final hora = DateFormat('yyyy-MM-dd HH:mm:ss').format(fecha);
    // Un salto de línea dentro del título rompería el formato de una línea.
    final tituloLimpio = titulo.replaceAll(RegExp(r'\s+'), ' ').trim();
    final detalleLimpio = detalle.replaceAll(RegExp(r'\s+'), ' ').trim();
    final cierre = detalleLimpio.isEmpty ? resultado : '$resultado $detalleLimpio';
    return '$hora | $accion | $uuid | «$tituloLimpio» | $cierre';
  }

  @override
  Future<void> registrar({
    required String accion,
    required String uuid,
    required String titulo,
    required String resultado,
    String detalle = '',
  }) async {
    final linea = formatearLinea(
      fecha: DateTime.now(),
      accion: accion,
      uuid: uuid,
      titulo: titulo,
      resultado: resultado,
      detalle: detalle,
    );
    try {
      final archivo = await _archivo();
      // FileMode.append agrega al final sin borrar lo anterior.
      await archivo.writeAsString('$linea\n', mode: FileMode.append, flush: true);
    } on FileSystemException catch (e) {
      throw AppException('No se pudo escribir en la bitácora de sincronización.', e);
    }
  }

  @override
  Future<List<String>> leer() async {
    try {
      final archivo = await _archivo();
      if (!await archivo.exists()) return [];
      final lineas = await archivo.readAsLines();
      return lineas.where((l) => l.trim().isNotEmpty).toList().reversed.toList();
    } on FileSystemException catch (e) {
      throw AppException('No se pudo leer la bitácora de sincronización.', e);
    }
  }

  @override
  Future<void> limpiar() async {
    try {
      final archivo = await _archivo();
      if (await archivo.exists()) await archivo.writeAsString('');
    } on FileSystemException catch (e) {
      throw AppException('No se pudo limpiar la bitácora de sincronización.', e);
    }
  }
}
