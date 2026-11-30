// Contrato (interfaz) del repositorio de álbumes.

import '../models/album.dart';

abstract interface class AlbumRepository {
  Future<List<AlbumResumen>> obtenerResumenes();

  Future<List<Album>> obtenerTodos();

  Future<Album> crear(String nombre, {String? descripcion});

  Future<void> eliminar(int id);
}
