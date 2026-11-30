import '../models/album.dart';

/// Contrato del repositorio de álbumes.
abstract interface class AlbumRepository {
  /// Álbumes con su cantidad de entradas y su foto de portada.
  Future<List<AlbumResumen>> obtenerResumenes();

  /// Todos los álbumes ordenados por nombre (para el selector del formulario).
  Future<List<Album>> obtenerTodos();

  /// Crea un álbum. Lanza AppException si ya existe uno con ese nombre (sin
  /// distinguir mayúsculas).
  Future<Album> crear(String nombre, {String? descripcion});

  /// Borra el álbum; sus entradas NO se borran, quedan "sin álbum" (RN11).
  Future<void> eliminar(int id);
}
