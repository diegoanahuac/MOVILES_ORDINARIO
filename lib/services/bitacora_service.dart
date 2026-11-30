// Bitácora de sincronización: anota en sync_log.txt cada envío o borrado en el servidor.

import 'dart:io';

import 'package:intl/intl.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

import '../core/errors/app_exception.dart';

abstract final class AccionBitacora {
  static const enviar = 'ENVIAR';
  static const borrar = 'BORRAR';
}

abstract final class ResultadoBitacora {
  static const ok = 'OK';
  static const pendiente = 'PENDIENTE';
  static const error = 'ERROR';
}

abstract interface class BitacoraService {
  Future<void> registrar({
    required String accion,
    required String uuid,
    required String titulo,
    required String resultado,
    String detalle = '',
  });

  Future<List<String>> leer();

  Future<void> limpiar();
}

class BitacoraServiceArchivo implements BitacoraService {
  BitacoraServiceArchivo({Future<Directory> Function()? carpeta})
      : _carpeta = carpeta ?? getApplicationDocumentsDirectory;

  static const nombreArchivo = 'sync_log.txt';

  final Future<Directory> Function() _carpeta;

  Future<File> _archivo() async => File(p.join((await _carpeta()).path, nombreArchivo));

  static String formatearLinea({
    required DateTime fecha,
    required String accion,
    required String uuid,
    required String titulo,
    required String resultado,
    String detalle = '',
  }) {
    final hora = DateFormat('yyyy-MM-dd HH:mm:ss').format(fecha);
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
