import 'dart:io';

import '../core/errors/app_exception.dart';
import '../domain/models/entrada_diario.dart';
import '../domain/models/huella_compartida.dart';
import '../domain/reglas/reglas_negocio.dart';
import '../domain/repositories/diario_repository.dart';
import 'api_service.dart';
import 'bitacora_service.dart';
import 'media_service.dart';
import 'preferencias_service.dart';

/// Resultado de reintentar los envíos pendientes.
class ResumenSync {
  final int enviadas;
  final int fallidas;

  /// Mensaje del último error, para mostrarlo al usuario si algo falló.
  final String? ultimoError;

  /// true si el último error fue que el servidor no respondió (sin red, URL
  /// equivocada o tiempo agotado). La UI lo usa para dar un aviso corto.
  final bool sinConexion;

  const ResumenSync({
    required this.enviadas,
    required this.fallidas,
    this.ultimoError,
    this.sinConexion = false,
  });

  bool get huboEnvios => enviadas + fallidas > 0;
}

/// "Compartir huella": envía al servidor las entradas que el usuario marcó
/// para compartir, lleva la cuenta de intentos y anota todo en la bitácora.
abstract interface class SyncService {
  /// Envía una entrada (y su foto) al servidor. Si sale bien devuelve la
  /// entrada con estado "sincronizada"; si falla la deja "pendiente" (o
  /// "error" tras 3 fallos, RN06) y lanza [AppException] para que la UI avise.
  Future<EntradaDiario> compartir(EntradaDiario entrada);

  /// Reenvía las entradas pendientes (RF15). Con [incluirErrores] también
  /// reintenta las que quedaron en "error".
  Future<ResumenSync> reintentarPendientes({bool incluirErrores = false});

  /// RN07: intenta borrar del servidor una entrada que se compartió. Devuelve
  /// false si no se pudo (la entrada local se borra de todos modos y la UI
  /// avisa). No lanza excepciones.
  Future<bool> eliminarDelServidor(EntradaDiario entrada);
}

class SyncServiceApi implements SyncService {
  SyncServiceApi(this._diario, this._api, this._preferencias, this._bitacora, this._media);

  final DiarioRepository _diario;
  final ApiService _api;
  final PreferenciasService _preferencias;
  final BitacoraService _bitacora;
  final MediaService _media;

  @override
  Future<EntradaDiario> compartir(EntradaDiario entrada) async {
    if (entrada.id == null) {
      throw const AppException('Guarda la entrada antes de compartirla.');
    }
    // Se vuelve a leer de la base para usar lo más reciente (contador de
    // intentos y si se sigue compartiendo).
    final actual = await _diario.obtenerPorId(entrada.id!);

    // Si el usuario la borró mientras se enviaban otras (por ejemplo durante
    // "Reintentar envíos"), ya no se publica (RN07). No cuenta como intento.
    if (actual == null) {
      throw const AppException('Esta entrada ya no existe en el teléfono; no se envió.');
    }

    // RN04 y RNF03: una entrada privada nunca sale del teléfono.
    if (!entrada.compartida || !actual.compartida) {
      throw const AppException('Esta entrada es privada; no se envía al servidor.');
    }

    // Sin alias no se puede compartir. No cuenta como intento fallido: la
    // entrada sigue pendiente hasta que el usuario configure su alias.
    final alias = await _preferencias.alias();
    if (alias == null || alias.trim().isEmpty) {
      throw const AppException('Configura tu alias en Ajustes para compartir.');
    }

    int? remoteId = actual.remoteId;
    try {
      final usuarioId = await _usuarioId(alias);
      final huella = await _registrar(actual, usuarioId, alias);
      remoteId = huella.id;
      await _subirFotoSiFalta(actual, huella, usuarioId);

      await _diario.actualizarSync(actual.id!,
          estado: EstadoSync.sincronizada, remoteId: huella.id, intentos: 0);
      await _anotar(AccionBitacora.enviar, actual, ResultadoBitacora.ok,
          'id remoto ${huella.id}');
      return actual.copyWith(
          estadoSync: EstadoSync.sincronizada, remoteId: huella.id, intentosSync: 0);
    } on AppException catch (e) {
      await _registrarFallo(actual, remoteId, e);
      rethrow;
    } catch (e) {
      // Un error que no se esperaba también cuenta como intento fallido y
      // queda en la bitácora; la UI recibe un AppException como siempre.
      final error = AppException('Ocurrió un error inesperado al enviar la huella.', e);
      await _registrarFallo(actual, remoteId, error);
      throw error;
    }
  }

  /// RN06: suma el intento fallido y lo anota en la bitácora. Tras 3 fallos
  /// seguidos (o si el servidor rechazó los datos) queda en "error" hasta que
  /// el usuario reintente.
  Future<void> _registrarFallo(EntradaDiario actual, int? remoteId, AppException e) async {
    final intentos = actual.intentosSync + 1;
    final definitivo = e is ServidorException && e.rechazoDefinitivo;
    final estado =
        definitivo || intentos >= maxIntentosSync ? EstadoSync.error : EstadoSync.pendiente;
    try {
      await _diario.actualizarSync(actual.id!,
          estado: estado, remoteId: remoteId, intentos: intentos);
    } on AppException {
      // Si ni siquiera se puede guardar el estado, la entrada sigue como
      // estaba y se reintentará; lo importante es avisar del error original.
    }
    await _anotar(
      AccionBitacora.enviar,
      actual,
      estado == EstadoSync.error ? ResultadoBitacora.error : ResultadoBitacora.pendiente,
      'intento $intentos de $maxIntentosSync: ${e.mensaje}',
    );
  }

  @override
  Future<ResumenSync> reintentarPendientes({bool incluirErrores = false}) async {
    final pendientes = await _diario.pendientesDeSincronizar(incluirErrores: incluirErrores);
    var enviadas = 0;
    var fallidas = 0;
    String? ultimoError;
    var sinConexion = false;
    for (final entrada in pendientes) {
      try {
        await compartir(entrada);
        enviadas++;
      } on AppException catch (e) {
        fallidas++;
        ultimoError = e.mensaje;
        sinConexion = e is ServidorException && e.sinRespuesta;
      }
    }
    return ResumenSync(
      enviadas: enviadas,
      fallidas: fallidas,
      ultimoError: ultimoError,
      sinConexion: sinConexion,
    );
  }

  @override
  Future<bool> eliminarDelServidor(EntradaDiario entrada) async {
    var actual = entrada;
    try {
      // Se vuelve a leer de la base: el envío pudo terminar mientras el
      // detalle estaba abierto y la pantalla todavía no conoce el id remoto.
      if (entrada.id != null) actual = await _diario.obtenerPorId(entrada.id!) ?? entrada;

      // Si nunca llegó al servidor no hay nada que borrar allá.
      final remoteId = actual.remoteId;
      if (remoteId == null) return true;

      final usuarioId = await _preferencias.usuarioId();
      if (usuarioId == null) {
        throw const AppException('No hay un usuario registrado en Ajustes.');
      }
      await _api.borrarHuella(remoteId, usuarioId);
      await _anotar(AccionBitacora.borrar, actual, ResultadoBitacora.ok, 'id remoto $remoteId');
      return true;
    } on AppException catch (e) {
      // 404: ya no existía en el servidor; el resultado es el mismo que borrarla.
      if (e is ServidorException && e.codigoHttp == 404) {
        await _anotar(AccionBitacora.borrar, actual, ResultadoBitacora.ok,
            'ya no existía en el servidor');
        return true;
      }
      // 403: la huella se compartió con otro alias (se cambió en Ajustes).
      final detalle = e is ServidorException && e.codigoHttp == 403
          ? '${e.mensaje}. Se compartió con otro alias: sólo ese alias puede borrarla.'
          : e.mensaje;
      await _anotar(AccionBitacora.borrar, actual, ResultadoBitacora.error, detalle);
      return false;
    }
  }

  // -------------------------------------------------------------------------
  // Pasos del envío
  // -------------------------------------------------------------------------

  /// Id del usuario en el servidor; si todavía no lo tiene, registra el alias.
  Future<int> _usuarioId(String alias) async {
    final guardado = await _preferencias.usuarioId();
    if (guardado != null) return guardado;
    final usuario = await _api.registrarUsuario(alias);
    await _preferencias.guardarUsuarioId(usuario.id);
    return usuario.id;
  }

  /// POST /huellas con las coordenadas redondeadas (RN05).
  Future<HuellaCompartida> _registrar(EntradaDiario entrada, int usuarioId, String alias) async {
    final paraEnviar = entrada.copyWith(
      latitud: redondearCoordenada(entrada.latitud),
      longitud: redondearCoordenada(entrada.longitud),
    );
    try {
      return await _api.registrarHuella(paraEnviar, usuarioId);
    } on ServidorException catch (e) {
      // 409 = esta huella ya llegó al servidor con otro alias (el usuario lo
      // cambió en Ajustes). Reintentar con el alias actual no sirve.
      if (e.codigoHttp == 409) {
        throw ServidorException(
          '${e.mensaje}. Se compartió antes con otro alias: vuelve a ponerlo en '
          'Ajustes para reenviarla.',
          codigoHttp: 409,
          causa: e,
        );
      }
      // 404 al registrar = el servidor ya no conoce a este usuario (por
      // ejemplo, se recreó su base de datos). Se registra el alias de nuevo y
      // se intenta una vez más.
      if (e.codigoHttp != 404) rethrow;
      await _preferencias.guardarUsuarioId(null);
      final nuevoId = await _usuarioId(alias);
      return _api.registrarHuella(paraEnviar, nuevoId);
    }
  }

  /// Sube la foto reducida (RN12) si la entrada tiene una y el servidor
  /// todavía no la tiene (por ejemplo, porque el envío anterior se cortó).
  Future<void> _subirFotoSiFalta(
    EntradaDiario entrada,
    HuellaCompartida huella,
    int usuarioId,
  ) async {
    if (!entrada.tieneFoto || huella.tieneFoto) return;
    final archivo = await _media.prepararParaSubir(entrada.foto!);
    try {
      await _api.subirFoto(huella.id, archivo, usuarioId);
    } finally {
      await _borrarTemporal(archivo);
    }
  }

  Future<void> _borrarTemporal(File archivo) async {
    try {
      if (await archivo.exists()) await archivo.delete();
    } on FileSystemException {
      // Es un archivo temporal: si no se puede borrar, iOS lo limpia después.
    }
  }

  /// Anota en la bitácora sin que un error al escribirla interrumpa el envío.
  Future<void> _anotar(String accion, EntradaDiario e, String resultado, String detalle) async {
    try {
      await _bitacora.registrar(
        accion: accion,
        uuid: e.uuid,
        titulo: e.titulo,
        resultado: resultado,
        detalle: detalle,
      );
    } on AppException {
      // La bitácora es informativa; el envío ya terminó (bien o mal).
    }
  }
}
