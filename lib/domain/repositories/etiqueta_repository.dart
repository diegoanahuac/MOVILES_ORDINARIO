// Contrato (interfaz) del repositorio de etiquetas.

import '../models/etiqueta.dart';

abstract interface class EtiquetaRepository {
  Future<List<Etiqueta>> obtenerTodas();

  Future<Etiqueta> crearOObtener(String nombre);
}
