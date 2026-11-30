import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:http/http.dart' as http;

import '../core/errors/app_exception.dart';
import '../domain/models/entrada_diario.dart';
import '../domain/models/huella_compartida.dart';
import 'preferencias_service.dart';

/// Respuesta de GET /salud.
class SaludServidor {
  final String estado;
  final String baseDeDatos;
  final String version;

  const SaludServidor({
    required this.estado,
    required this.baseDeDatos,
    required this.version,
  });

  /// El servidor y su base de datos responden bien.
  bool get todoBien => estado == 'ok' && baseDeDatos == 'ok';
}

/// Cliente del servicio web de Huellas (FastAPI). Cada método corresponde a
/// una ruta del contrato (docs/proyecto_final/REQUISITOS.md, sección 7).
///
/// Todos los errores (sin conexión, tiempo agotado, HTTPS que no se pudo
/// establecer, respuesta 4xx/5xx, JSON inválido) llegan como
/// [ServidorException] con un mensaje en español.
abstract interface class ApiService {
  /// GET /salud. Con [url] se prueba otra dirección antes de guardarla.
  Future<SaludServidor> salud({String? url});

  /// POST /usuarios: registra el alias o recupera el que ya existía.
  Future<({int id, String alias})> registrarUsuario(String alias);

  /// POST /huellas. Si ya existía una huella con el mismo uuid, el servidor
  /// devuelve esa misma en lugar de crear otra (RN13).
  Future<HuellaCompartida> registrarHuella(EntradaDiario entrada, int usuarioId);

  /// POST /huellas/{id}/foto (multipart, campo "archivo").
  Future<HuellaCompartida> subirFoto(int remoteId, File foto, int usuarioId);

  /// GET /huellas con paginación y filtro opcional por ánimo.
  Future<PaginaHuellas> listarHuellas({
    int limite = 20,
    int desplazamiento = 0,
    EstadoAnimo? animo,
    int? usuarioId,
  });

  /// GET /huellas/{id}.
  Future<HuellaCompartida> obtenerHuella(int id);

  /// DELETE /huellas/{id}?usuario_id= (sólo el autor puede borrarla, RN08).
  Future<void> borrarHuella(int id, int usuarioId);
}

class ApiServiceHttp implements ApiService {
  /// [tiempoEspera] sólo se cambia en las pruebas (para no esperar 10 s).
  ApiServiceHttp(
    this._cliente,
    this._preferencias, {
    this.tiempoEspera = const Duration(seconds: 10),
  });

  final http.Client _cliente;
  final PreferenciasService _preferencias;

  /// RNF04: ninguna llamada espera más de 10 s.
  final Duration tiempoEspera;

  static const _json = {'Content-Type': 'application/json; charset=utf-8'};

  @override
  Future<SaludServidor> salud({String? url}) async {
    final uri = await _uri('/salud', url: url);
    final json = await _ejecutar(() => _cliente.get(uri));
    return _convertir(json, (m) => SaludServidor(
          estado: m['estado'] as String,
          baseDeDatos: m['base_de_datos'] as String,
          version: m['version'] as String,
        ));
  }

  @override
  Future<({int id, String alias})> registrarUsuario(String alias) async {
    final uri = await _uri('/usuarios');
    final json = await _ejecutar(() => _cliente.post(
          uri,
          headers: _json,
          body: jsonEncode({'alias': alias.trim()}),
        ));
    return _convertir(json, (m) => (id: m['id'] as int, alias: m['alias'] as String));
  }

  @override
  Future<HuellaCompartida> registrarHuella(EntradaDiario entrada, int usuarioId) async {
    final uri = await _uri('/huellas');
    final cuerpo = {
      'uuid_cliente': entrada.uuid,
      'usuario_id': usuarioId,
      'titulo': entrada.titulo,
      'contenido': entrada.contenido,
      // ISO 8601 con la hora local del teléfono (sin zona), como pide el contrato.
      'fecha': entrada.fecha.toIso8601String(),
      'latitud': entrada.latitud,
      'longitud': entrada.longitud,
      'animo': entrada.animo.name,
      'calificacion': entrada.calificacion,
    };
    final json = await _ejecutar(() => _cliente.post(uri, headers: _json, body: jsonEncode(cuerpo)));
    return _convertir(json, HuellaCompartida.fromJson);
  }

  @override
  Future<HuellaCompartida> subirFoto(int remoteId, File foto, int usuarioId) async {
    final uri = await _uri('/huellas/$remoteId/foto', query: {'usuario_id': '$usuarioId'});
    final json = await _ejecutar(() async {
      final peticion = http.MultipartRequest('POST', uri)
        ..files.add(await http.MultipartFile.fromPath('archivo', foto.path));
      return http.Response.fromStream(await _cliente.send(peticion));
    });
    return _convertir(json, HuellaCompartida.fromJson);
  }

  @override
  Future<PaginaHuellas> listarHuellas({
    int limite = 20,
    int desplazamiento = 0,
    EstadoAnimo? animo,
    int? usuarioId,
  }) async {
    final uri = await _uri('/huellas', query: {
      'limite': '$limite',
      'desplazamiento': '$desplazamiento',
      if (animo != null) 'animo': animo.name,
      if (usuarioId != null) 'usuario_id': '$usuarioId',
    });
    final json = await _ejecutar(() => _cliente.get(uri));
    return _convertir(json, PaginaHuellas.fromJson);
  }

  @override
  Future<HuellaCompartida> obtenerHuella(int id) async {
    final uri = await _uri('/huellas/$id');
    final json = await _ejecutar(() => _cliente.get(uri));
    return _convertir(json, HuellaCompartida.fromJson);
  }

  @override
  Future<void> borrarHuella(int id, int usuarioId) async {
    final uri = await _uri('/huellas/$id', query: {'usuario_id': '$usuarioId'});
    await _ejecutar(() => _cliente.delete(uri)); // 204: sin cuerpo.
  }

  // -------------------------------------------------------------------------
  // Ayudantes: armar la URL, ejecutar con tiempo de espera y traducir errores.
  // -------------------------------------------------------------------------

  /// Une la URL base guardada en Ajustes (o [url]) con la [ruta].
  Future<Uri> _uri(String ruta, {Map<String, String>? query, String? url}) async {
    final base = normalizarUrlServidor(url ?? await _preferencias.urlServidor());
    final uri = Uri.tryParse('$base$ruta');
    if (uri == null || !(uri.isScheme('http') || uri.isScheme('https')) || uri.host.isEmpty) {
      throw const ServidorException('La URL del servidor no es válida. Revísala en Ajustes.');
    }
    return query == null ? uri : uri.replace(queryParameters: query);
  }

  /// Ejecuta la petición con un límite de 10 s y devuelve el JSON de la
  /// respuesta (o null si vino vacía, como en el 204 de DELETE).
  Future<Object?> _ejecutar(Future<http.Response> Function() peticion) async {
    final http.Response respuesta;
    try {
      respuesta = await peticion().timeout(tiempoEspera);
    } on TimeoutException catch (e) {
      throw ServidorException(
          'El servidor tardó más de ${tiempoEspera.inSeconds} s en responder.',
          causa: e);
    } on SocketException catch (e) {
      throw ServidorException(
          'No hay conexión con el servidor. Revisa tu Wi-Fi y la URL en Ajustes.',
          causa: e);
    } on http.ClientException catch (e) {
      throw ServidorException(
          'No hay conexión con el servidor. Revisa tu Wi-Fi y la URL en Ajustes.',
          causa: e);
    } on FileSystemException catch (e) {
      throw ServidorException('No se pudo leer la foto para enviarla.', causa: e);
    } on TlsException catch (e) {
      // Pasa si en Ajustes se escribe https:// y el servidor sólo habla HTTP
      // (el de la Mac), o si su certificado no es válido.
      throw ServidorException(
          'No se pudo hacer una conexión segura (HTTPS). Si el servidor está en '
          'tu Mac o en tu red local, usa http:// en Ajustes.',
          causa: e);
    } on IOException catch (e) {
      // Respaldo para cualquier otro error de red (por ejemplo HttpException).
      throw ServidorException(
          'No hay conexión con el servidor. Revisa tu Wi-Fi y la URL en Ajustes.',
          causa: e);
    }

    // FastAPI responde UTF-8; se decodifica a mano para que los acentos no
    // salgan mal si el encabezado no trae "charset".
    final texto = utf8.decode(respuesta.bodyBytes, allowMalformed: true);
    final codigo = respuesta.statusCode;
    if (codigo < 200 || codigo >= 300) {
      throw ServidorException(
        _detalleDeError(texto) ?? 'El servidor respondió con un error ($codigo).',
        codigoHttp: codigo,
      );
    }
    if (texto.trim().isEmpty) return null;
    try {
      return jsonDecode(texto);
    } on FormatException catch (e) {
      throw ServidorException('La respuesta del servidor no es válida.',
          codigoHttp: codigo, causa: e);
    }
  }

  /// Todos los errores del servidor traen {"detalle": "mensaje en español"}.
  String? _detalleDeError(String texto) {
    try {
      final json = jsonDecode(texto);
      if (json is Map<String, dynamic> && json['detalle'] is String) {
        return json['detalle'] as String;
      }
    } on FormatException {
      // No era JSON (por ejemplo una página de error de otro servidor).
    }
    return null;
  }

  /// Convierte el JSON en un objeto del dominio; si no tiene la forma esperada
  /// lanza un error entendible en lugar de un TypeError.
  T _convertir<T>(Object? json, T Function(Map<String, dynamic> mapa) crear) {
    try {
      if (json is! Map<String, dynamic>) throw const FormatException('Se esperaba un objeto JSON');
      return crear(json);
    } on FormatException catch (e) {
      throw ServidorException('La respuesta del servidor no es válida.', causa: e);
    } on TypeError catch (e) {
      throw ServidorException('La respuesta del servidor no es válida.', causa: e);
    }
  }
}
