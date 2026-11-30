import '../models/entrada_diario.dart';

/// Contrato del repositorio de entradas (principio de inversión de dependencias).
///
/// La interfaz de usuario sólo conoce esta abstracción; la implementación
/// concreta (SQLite) vive en la capa de datos y puede cambiarse sin tocar
/// las pantallas.
abstract interface class DiarioRepository {
  /// Entradas de la más reciente a la más antigua, con sus etiquetas.
  /// Se pueden filtrar por ánimo y por álbum.
  Future<List<EntradaDiario>> obtenerTodas({EstadoAnimo? animo, int? albumId});

  /// Una entrada con sus etiquetas, o null si no existe.
  Future<EntradaDiario?> obtenerPorId(int id);

  /// Inserta (si no tiene id) o actualiza la entrada, todo en una sola
  /// transacción. Si llega [etiquetaIds], sus etiquetas se reemplazan por
  /// ésas; si es null, se conservan las que ya tenía (al actualizar).
  /// Devuelve la entrada guardada (con id y etiquetas).
  Future<EntradaDiario> guardar(EntradaDiario entrada, {List<int>? etiquetaIds});

  /// Borra la entrada del teléfono (y su foto). No toca el servidor: eso lo
  /// hace SyncService.eliminarDelServidor (RN07).
  Future<void> eliminar(EntradaDiario entrada);

  /// Entradas compartidas que faltan por enviar al servidor. Con
  /// [incluirErrores] también regresa las que fallaron 3 veces (RN06).
  Future<List<EntradaDiario>> pendientesDeSincronizar({bool incluirErrores = false});

  /// Actualiza sólo las columnas de sincronización de una entrada.
  Future<void> actualizarSync(
    int id, {
    required EstadoSync estado,
    int? remoteId,
    required int intentos,
  });

  /// Entradas de un álbum que tienen foto (para la cuadrícula del álbum).
  Future<List<EntradaDiario>> entradasConFotoDeAlbum(int albumId);

  /// Deja privada la entrada con ese [uuid] (si existe en este teléfono):
  /// compartida = false, estado "local", sin id remoto y sin intentos. Se usa
  /// cuando el usuario borra su huella del servidor desde Explorar.
  Future<void> dejarDeCompartir(String uuid);
}
