import 'package:sqflite/sqflite.dart';

import '../../core/errors/app_exception.dart';
import '../../domain/models/etiqueta.dart';
import '../../domain/reglas/reglas_negocio.dart';
import '../../domain/repositories/etiqueta_repository.dart';
import '../datasources/diario_database.dart';

/// Implementación del repositorio de etiquetas con SQLite.
class EtiquetaRepositorySqlite implements EtiquetaRepository {
  EtiquetaRepositorySqlite(this._fuente);

  final DiarioDatabase _fuente;

  static const _etiquetas = DiarioDatabase.tablaEtiquetas;

  @override
  Future<List<Etiqueta>> obtenerTodas() async {
    try {
      final db = await _fuente.database;
      final filas = await db.query(_etiquetas, orderBy: 'nombre COLLATE NOCASE');
      return filas.map(Etiqueta.fromMap).toList();
    } on DatabaseException catch (e) {
      throw AppException('No se pudieron leer las etiquetas.', e);
    }
  }

  @override
  Future<Etiqueta> crearOObtener(String nombre) async {
    final error = validarNuevaEtiqueta(nombre, const []);
    if (error != null) throw AppException(error);
    final limpio = nombre.trim();
    try {
      // RN10: si ya existe una con el mismo nombre (sin distinguir mayúsculas)
      // se reutiliza. Se compara en Dart porque COLLATE NOCASE de SQLite no
      // iguala letras con acento ("Ñ" y "ñ").
      final existente = (await obtenerTodas())
          .where((e) => normalizarNombre(e.nombre) == normalizarNombre(limpio))
          .firstOrNull;
      if (existente != null) return existente;

      final db = await _fuente.database;
      final id = await db.insert(_etiquetas, {'nombre': limpio});
      return Etiqueta(id: id, nombre: limpio);
    } on DatabaseException catch (e) {
      throw AppException('No se pudo crear la etiqueta.', e);
    }
  }
}
