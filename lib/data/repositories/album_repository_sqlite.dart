import 'package:sqflite/sqflite.dart';

import '../../core/errors/app_exception.dart';
import '../../domain/models/album.dart';
import '../../domain/reglas/reglas_negocio.dart';
import '../../domain/repositories/album_repository.dart';
import '../datasources/diario_database.dart';

/// Implementación del repositorio de álbumes con SQLite.
class AlbumRepositorySqlite implements AlbumRepository {
  AlbumRepositorySqlite(this._fuente);

  final DiarioDatabase _fuente;

  static const _albumes = DiarioDatabase.tablaAlbumes;
  static const _entradas = DiarioDatabase.tablaEntradas;

  @override
  Future<List<AlbumResumen>> obtenerResumenes() async {
    try {
      final db = await _fuente.database;
      // LEFT JOIN para que también salgan los álbumes vacíos (cantidad 0).
      // La portada es la foto de la entrada más reciente del álbum.
      final filas = await db.rawQuery('''
        SELECT a.id, a.nombre, a.descripcion, a.creado_en,
               COUNT(e.id) AS cantidad,
               (SELECT f.foto FROM $_entradas f
                 WHERE f.album_id = a.id AND f.foto IS NOT NULL AND f.foto <> ''
                 ORDER BY f.fecha DESC LIMIT 1) AS foto_portada
        FROM $_albumes a
        LEFT JOIN $_entradas e ON e.album_id = a.id
        GROUP BY a.id
        ORDER BY a.nombre COLLATE NOCASE
      ''');
      return [
        for (final fila in filas)
          AlbumResumen(
            album: Album.fromMap(fila),
            cantidad: fila['cantidad'] as int,
            fotoPortada: fila['foto_portada'] as String?,
          ),
      ];
    } on DatabaseException catch (e) {
      throw AppException('No se pudieron leer tus álbumes.', e);
    } on FormatException catch (e) {
      throw AppException('Un álbum guardado está dañado.', e);
    }
  }

  @override
  Future<List<Album>> obtenerTodos() async {
    try {
      final db = await _fuente.database;
      final filas = await db.query(_albumes, orderBy: 'nombre COLLATE NOCASE');
      return filas.map(Album.fromMap).toList();
    } on DatabaseException catch (e) {
      throw AppException('No se pudieron leer tus álbumes.', e);
    } on FormatException catch (e) {
      throw AppException('Un álbum guardado está dañado.', e);
    }
  }

  @override
  Future<Album> crear(String nombre, {String? descripcion}) async {
    final error = validarNombreAlbum(nombre);
    if (error != null) throw AppException(error);
    final limpio = nombre.trim();
    final texto = descripcion?.trim();
    try {
      final db = await _fuente.database;
      // El nombre es único sin distinguir mayúsculas. Se revisa en Dart porque
      // COLLATE NOCASE de SQLite no compara bien letras con acento ("Á" y "á").
      final existentes = await obtenerTodos();
      if (existentes.any((a) => normalizarNombre(a.nombre) == normalizarNombre(limpio))) {
        throw AppException('Ya tienes un álbum llamado "$limpio".');
      }
      final album = Album(
        nombre: limpio,
        descripcion: (texto == null || texto.isEmpty) ? null : texto,
        creadoEn: DateTime.now(),
      );
      final id = await db.insert(_albumes, album.toMap());
      return Album(
        id: id,
        nombre: album.nombre,
        descripcion: album.descripcion,
        creadoEn: album.creadoEn,
      );
    } on DatabaseException catch (e) {
      if (e.isUniqueConstraintError()) {
        throw AppException('Ya tienes un álbum llamado "$limpio".', e);
      }
      throw AppException('No se pudo crear el álbum.', e);
    }
  }

  @override
  Future<void> eliminar(int id) async {
    try {
      final db = await _fuente.database;
      await db.transaction((txn) async {
        // RN11: las entradas del álbum no se borran, quedan "sin álbum".
        // La llave foránea ya tiene ON DELETE SET NULL; se hace también aquí
        // para que la regla no dependa de cómo se creó la base.
        await txn.update(_entradas, {'album_id': null},
            where: 'album_id = ?', whereArgs: [id]);
        await txn.delete(_albumes, where: 'id = ?', whereArgs: [id]);
      });
    } on DatabaseException catch (e) {
      throw AppException('No se pudo eliminar el álbum.', e);
    }
  }
}
