// Contrato (interfaz) del repositorio de entradas del diario.

import '../models/entrada_diario.dart';

abstract interface class DiarioRepository {
  Future<List<EntradaDiario>> obtenerTodas({EstadoAnimo? animo, int? albumId});

  Future<EntradaDiario?> obtenerPorId(int id);

  Future<EntradaDiario> guardar(EntradaDiario entrada, {List<int>? etiquetaIds});

  Future<void> eliminar(EntradaDiario entrada);

  Future<List<EntradaDiario>> pendientesDeSincronizar({bool incluirErrores = false});

  Future<void> actualizarSync(
    int id, {
    required EstadoSync estado,
    int? remoteId,
    required int intentos,
  });

  Future<List<EntradaDiario>> entradasConFotoDeAlbum(int albumId);

  Future<void> dejarDeCompartir(String uuid);
}
