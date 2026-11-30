// Ajustes de "Compartir" en SharedPreferences: URL del servidor, alias e id de usuario.

import 'package:shared_preferences/shared_preferences.dart';

import '../core/errors/app_exception.dart';

abstract interface class PreferenciasService {
  Future<String> urlServidor();
  Future<void> guardarUrlServidor(String url);

  Future<String?> alias();
  Future<void> guardarAlias(String alias);

  Future<int?> usuarioId();
  Future<void> guardarUsuarioId(int? id);
}

String normalizarUrlServidor(String url) {
  var limpia = url.trim();
  while (limpia.endsWith('/')) {
    limpia = limpia.substring(0, limpia.length - 1);
  }
  return limpia;
}

class PreferenciasServiceLocal implements PreferenciasService {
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
