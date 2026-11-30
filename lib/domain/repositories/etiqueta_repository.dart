import '../models/etiqueta.dart';

/// Contrato del repositorio de etiquetas.
abstract interface class EtiquetaRepository {
  /// Todas las etiquetas ordenadas por nombre.
  Future<List<Etiqueta>> obtenerTodas();

  /// Devuelve la etiqueta con ese nombre si ya existe (sin distinguir
  /// mayúsculas) o la crea. Así una etiqueta nunca se repite (RN10).
  Future<Etiqueta> crearOObtener(String nombre);
}
