import 'package:sqflite/sqflite.dart';

import '../../core/errors/app_exception.dart';
import '../../domain/models/entrada_diario.dart';
import '../../domain/models/etiqueta.dart';
import '../../domain/reglas/reglas_negocio.dart';
import '../../domain/repositories/diario_repository.dart';
import '../../services/media_service.dart';
import '../datasources/diario_database.dart';

/// Implementación del repositorio de entradas usando SQLite (paquete sqflite).
///
/// Todas las operaciones van envueltas en try-catch: los errores de la base de
/// datos se traducen a [AppException] con un mensaje entendible.
class DiarioRepositorySqlite implements DiarioRepository {
  DiarioRepositorySqlite(this._fuente, this._media);

  final DiarioDatabase _fuente;
  final MediaService _media;

  static const _entradas = DiarioDatabase.tablaEntradas;
  static const _relacion = DiarioDatabase.tablaEntradaEtiquetas;

  @override
  Future<List<EntradaDiario>> obtenerTodas({EstadoAnimo? animo, int? albumId}) async {
    try {
      final db = await _fuente.database;
      // Se arma el WHERE sólo con los filtros que llegaron.
      final condiciones = <String>[];
      final argumentos = <Object>[];
      if (animo != null) {
        condiciones.add('animo = ?');
        argumentos.add(animo.name);
      }
      if (albumId != null) {
        condiciones.add('album_id = ?');
        argumentos.add(albumId);
      }
      final filas = await db.query(
        _entradas,
        where: condiciones.isEmpty ? null : condiciones.join(' AND '),
        whereArgs: argumentos.isEmpty ? null : argumentos,
        orderBy: 'fecha DESC',
      );
      final etiquetas = await _etiquetasPorEntrada(db);
      return [
        for (final fila in filas)
          EntradaDiario.fromMap(fila, etiquetas: etiquetas[fila['id']] ?? const []),
      ];
    } on DatabaseException catch (e) {
      throw AppException('No se pudieron leer tus entradas.', e);
    } on FormatException catch (e) {
      throw AppException('Una entrada guardada está dañada.', e);
    }
  }

  @override
  Future<EntradaDiario?> obtenerPorId(int id) async {
    try {
      final db = await _fuente.database;
      final filas = await db.query(_entradas, where: 'id = ?', whereArgs: [id], limit: 1);
      if (filas.isEmpty) return null;
      final etiquetas = await _etiquetasPorEntrada(db, entradaId: id);
      return EntradaDiario.fromMap(filas.first, etiquetas: etiquetas[id] ?? const []);
    } on DatabaseException catch (e) {
      throw AppException('No se pudo abrir la entrada.', e);
    } on FormatException catch (e) {
      throw AppException('La entrada guardada está dañada.', e);
    }
  }

  @override
  Future<EntradaDiario> guardar(EntradaDiario entrada, {List<int>? etiquetaIds}) async {
    // RN13: el uuid identifica la entrada en el servidor; no puede ir vacío.
    if (entrada.uuid.trim().isEmpty) {
      throw const AppException('La entrada no tiene identificador (uuid).');
    }
    final ids = etiquetaIds?.toSet(); // Sin ids repetidos.
    if (ids != null && ids.length > maxEtiquetasPorEntrada) {
      throw const AppException(
          'Una entrada lleva como máximo $maxEtiquetasPorEntrada etiquetas.');
    }
    try {
      final db = await _fuente.database;
      // Transacción: la entrada y sus etiquetas se guardan juntas. Si algo
      // falla (por ejemplo una etiqueta que no existe) no se guarda nada.
      final id = await db.transaction((txn) async {
        final int id;
        if (entrada.id == null) {
          id = await txn.insert(_entradas, entrada.toMap());
        } else {
          id = entrada.id!;
          await txn.update(_entradas, entrada.toMap(), where: 'id = ?', whereArgs: [id]);
        }
        // Sin lista de etiquetas (null) se conservan las que ya tenía.
        if (ids != null) {
          await txn.delete(_relacion, where: 'entrada_id = ?', whereArgs: [id]);
          for (final etiquetaId in ids) {
            await txn.insert(_relacion, {'entrada_id': id, 'etiqueta_id': etiquetaId});
          }
        }
        return id;
      });
      // Se vuelve a leer para regresar la entrada con su id y sus etiquetas.
      final guardada = await obtenerPorId(id);
      return guardada ?? entrada.copyWith(id: id);
    } on DatabaseException catch (e) {
      throw AppException('No se pudo guardar la entrada.', e);
    }
  }

  @override
  Future<void> eliminar(EntradaDiario entrada) async {
    try {
      final db = await _fuente.database;
      // Sus filas de entrada_etiquetas se borran solas (ON DELETE CASCADE).
      await db.delete(_entradas, where: 'id = ?', whereArgs: [entrada.id]);
      // La foto vive fuera de la base; se borra después de eliminar el registro.
      if (entrada.tieneFoto) await _media.borrarFoto(entrada.foto!);
    } on DatabaseException catch (e) {
      throw AppException('No se pudo eliminar la entrada.', e);
    }
  }

  @override
  Future<List<EntradaDiario>> pendientesDeSincronizar({bool incluirErrores = false}) async {
    try {
      final db = await _fuente.database;
      final estados = [
        EstadoSync.pendiente.name,
        if (incluirErrores) EstadoSync.error.name,
      ];
      final marcadores = List.filled(estados.length, '?').join(', ');
      // RN04: sólo las entradas con "Compartir" activo.
      final filas = await db.query(
        _entradas,
        where: 'compartida = 1 AND estado_sync IN ($marcadores)',
        whereArgs: estados,
        orderBy: 'fecha ASC',
      );
      return filas.map(EntradaDiario.fromMap).toList();
    } on DatabaseException catch (e) {
      throw AppException('No se pudieron leer las entradas pendientes de enviar.', e);
    } on FormatException catch (e) {
      throw AppException('Una entrada guardada está dañada.', e);
    }
  }

  @override
  Future<void> actualizarSync(
    int id, {
    required EstadoSync estado,
    int? remoteId,
    required int intentos,
  }) async {
    try {
      final db = await _fuente.database;
      final valores = <String, Object?>{
        'estado_sync': estado.name,
        'intentos_sync': intentos,
      };
      // Si no llega un id remoto se conserva el que ya tenía.
      if (remoteId != null) valores['remote_id'] = remoteId;
      await db.update(_entradas, valores, where: 'id = ?', whereArgs: [id]);
    } on DatabaseException catch (e) {
      throw AppException('No se pudo actualizar el estado de envío.', e);
    }
  }

  @override
  Future<List<EntradaDiario>> entradasConFotoDeAlbum(int albumId) async {
    try {
      final db = await _fuente.database;
      final filas = await db.query(
        _entradas,
        where: "album_id = ? AND foto IS NOT NULL AND foto <> ''",
        whereArgs: [albumId],
        orderBy: 'fecha DESC',
      );
      return filas.map(EntradaDiario.fromMap).toList();
    } on DatabaseException catch (e) {
      throw AppException('No se pudieron leer las fotos del álbum.', e);
    } on FormatException catch (e) {
      throw AppException('Una entrada guardada está dañada.', e);
    }
  }

  @override
  Future<void> dejarDeCompartir(String uuid) async {
    try {
      final db = await _fuente.database;
      await db.update(
        _entradas,
        {
          'compartida': 0,
          'estado_sync': EstadoSync.local.name,
          'remote_id': null,
          'intentos_sync': 0,
        },
        where: 'uuid = ?',
        whereArgs: [uuid],
      );
    } on DatabaseException catch (e) {
      throw AppException('No se pudo marcar la entrada como privada.', e);
    }
  }

  /// Lee las etiquetas con un JOIN y las agrupa por id de entrada. Si llega
  /// [entradaId] sólo trae las de esa entrada.
  Future<Map<int, List<Etiqueta>>> _etiquetasPorEntrada(
    DatabaseExecutor db, {
    int? entradaId,
  }) async {
    final filas = await db.rawQuery('''
      SELECT ee.entrada_id, e.id, e.nombre
      FROM $_relacion ee
      JOIN ${DiarioDatabase.tablaEtiquetas} e ON e.id = ee.etiqueta_id
      ${entradaId == null ? '' : 'WHERE ee.entrada_id = ?'}
      ORDER BY e.nombre COLLATE NOCASE
    ''', entradaId == null ? const [] : [entradaId]);
    final resultado = <int, List<Etiqueta>>{};
    for (final fila in filas) {
      resultado.putIfAbsent(fila['entrada_id'] as int, () => []).add(Etiqueta.fromMap(fila));
    }
    return resultado;
  }
}
