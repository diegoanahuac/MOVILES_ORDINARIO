import 'package:shared_preferences/shared_preferences.dart';

import '../core/errors/app_exception.dart';

/// Ajustes de la función "Compartir": URL del servidor, alias e id de usuario.
///
/// Son datos simples, así que van en SharedPreferences (los registros del
/// diario van en SQLite). El bloqueo con Face ID vive en AuthService.
abstract interface class PreferenciasService {
  /// URL base del servicio web, sin "/" al final.
  Future<String> urlServidor();
  Future<void> guardarUrlServidor(String url);

  /// Alias con el que el usuario comparte, o null si no lo ha configurado.
  Future<String?> alias();
  Future<void> guardarAlias(String alias);

  /// Id que devolvió POST /usuarios para el alias, o null si aún no se registra.
  Future<int?> usuarioId();
  Future<void> guardarUsuarioId(int? id);
}

/// Quita espacios y las "/" del final: "http://x:8000/" -> "http://x:8000".
String normalizarUrlServidor(String url) {
  var limpia = url.trim();
  while (limpia.endsWith('/')) {
    limpia = limpia.substring(0, limpia.length - 1);
  }
  return limpia;
}

class PreferenciasServiceLocal implements PreferenciasService {
  /// En el simulador la Mac es 127.0.0.1. En el iPhone se cambia en Ajustes
  /// por la IP de la Mac en la red Wi-Fi (por ejemplo http://192.168.1.10:8000),
  /// o se compila con `--dart-define=HUELLAS_URL=http://<IP-de-la-Mac>:8000`.
  static const urlPorOmision = String.fromEnvironment('HUELLAS_URL',
      defaultValue: 'http://127.0.0.1:8000');

  static const _claveUrl = 'url_servidor';
  static const _claveAlias = 'alias';
  static const _claveUsuarioId = 'usuario_id';

  Future<SharedPreferences> _prefs() async {
    try {
      return await SharedPreferences.getInstance();
    } catch (e) {
      throw AppException('No se pudieron leer los ajustes de la app.', e);
    }
  }

  @override
  Future<String> urlServidor() async =>
      (await _prefs()).getString(_claveUrl) ?? urlPorOmision;

  @override
  Future<void> guardarUrlServidor(String url) async {
    final prefs = await _prefs();
    final nueva = normalizarUrlServidor(url);
    // Otro servidor tiene otra base de datos: el id de usuario ya no sirve.
    if (nueva != (prefs.getString(_claveUrl) ?? urlPorOmision)) {
      await prefs.remove(_claveUsuarioId);
    }
    await prefs.setString(_claveUrl, nueva);
  }

  @override
  Future<String?> alias() async => (await _prefs()).getString(_claveAlias);

  @override
  Future<void> guardarAlias(String alias) async {
    final prefs = await _prefs();
    final nuevo = alias.trim();
    // Con otro alias se es otro usuario: hay que registrarse de nuevo.
    if (nuevo != prefs.getString(_claveAlias)) {
      await prefs.remove(_claveUsuarioId);
    }
    await prefs.setString(_claveAlias, nuevo);
  }

  @override
  Future<int?> usuarioId() async => (await _prefs()).getInt(_claveUsuarioId);

  @override
  Future<void> guardarUsuarioId(int? id) async {
    final prefs = await _prefs();
    if (id == null) {
      await prefs.remove(_claveUsuarioId);
    } else {
      await prefs.setInt(_claveUsuarioId, id);
    }
  }
}
