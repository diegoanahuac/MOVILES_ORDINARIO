// Compartir huellas: envía entradas al servidor, reintenta las pendientes y anota en la bitácora.
// ignore_for_file: empty_catches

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

class ResumenSync {
  final int enviadas;
  final int fallidas;

  final String? ultimoError;

  final bool sinConexion;

  const ResumenSync({
    required this.enviadas,
    required this.fallidas,
    this.ultimoError,
    this.sinConexion = false,
  });

  bool get huboEnvios => enviadas + fallidas > 0;
}

abstract interface class SyncService {
  Future<EntradaDiario> compartir(EntradaDiario entrada);

  Future<ResumenSync> reintentarPendientes({bool incluirErrores = false});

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
    final actual = await _diario.obtenerPorId(entrada.id!);

    if (actual == null) {
      throw const AppException('Esta entrada ya no existe en el teléfono; no se envió.');
    }

    if (!entrada.compartida || !actual.compartida) {
      throw const AppException('Esta entrada es privada; no se envía al servidor.');
    }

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
      final error = AppException('Ocurrió un error inesperado al enviar la huella.', e);
      await _registrarFallo(actual, remoteId, error);
      throw error;
    }
  }

  Future<void> _registrarFallo(EntradaDiario actual, int? remoteId, AppException e) async {
    final intentos = actual.intentosSync + 1;
    final definitivo = e is ServidorException && e.rechazoDefinitivo;
    final estado =
        definitivo || intentos >= maxIntentosSync ? EstadoSync.error : EstadoSync.pendiente;
    try {
      await _diario.actualizarSync(actual.id!,
          estado: estado, remoteId: remoteId, intentos: intentos);
    } on AppException {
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
      if (entrada.id != null) actual = await _diario.obtenerPorId(entrada.id!) ?? entrada;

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
      if (e is ServidorException && e.codigoHttp == 404) {
        await _anotar(AccionBitacora.borrar, actual, ResultadoBitacora.ok,
            'ya no existía en el servidor');
        return true;
      }
      final detalle = e is ServidorException && e.codigoHttp == 403
          ? '${e.mensaje}. Se compartió con otro alias: sólo ese alias puede borrarla.'
          : e.mensaje;
      await _anotar(AccionBitacora.borrar, actual, ResultadoBitacora.error, detalle);
      return false;
    }
  }

  Future<int> _usuarioId(String alias) async {
    final guardado = await _preferencias.usuarioId();
    if (guardado != null) return guardado;
    final usuario = await _api.registrarUsuario(alias);
    await _preferencias.guardarUsuarioId(usuario.id);
    return usuario.id;
  }

  Future<HuellaCompartida> _registrar(EntradaDiario entrada, int usuarioId, String alias) async {
    final paraEnviar = entrada.copyWith(
      latitud: redondearCoordenada(entrada.latitud),
      longitud: redondearCoordenada(entrada.longitud),
    );
    try {
      return await _api.registrarHuella(paraEnviar, usuarioId);
    } on ServidorException catch (e) {
      if (e.codigoHttp == 409) {
        throw ServidorException(
          '${e.mensaje}. Se compartió antes con otro alias: vuelve a ponerlo en '
          'Ajustes para reenviarla.',
          codigoHttp: 409,
          causa: e,
        );
      }
      if (e.codigoHttp != 404) rethrow;
      await _preferencias.guardarUsuarioId(null);
      final nuevoId = await _usuarioId(alias);
      return _api.registrarHuella(paraEnviar, nuevoId);
    }
  }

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
    }
  }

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
    }
  }
}
