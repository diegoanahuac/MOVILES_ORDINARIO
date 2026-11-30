/// Error controlado de la aplicación, con un mensaje apto para mostrarse al
/// usuario. Las capas inferiores atrapan excepciones de plugins o de SQLite y
/// las convierten en [AppException] para que la UI no dependa de ellas.
class AppException implements Exception {
  final String mensaje;
  final Object? causa;

  const AppException(this.mensaje, [this.causa]);

  @override
  String toString() =>
      causa == null ? 'AppException: $mensaje' : 'AppException: $mensaje ($causa)';
}

/// El usuario negó un permiso de hardware (cámara, micrófono, ubicación…).
class PermisoDenegadoException extends AppException {
  const PermisoDenegadoException(super.mensaje, [super.causa]);
}

/// Error al hablar con el servicio web. [codigoHttp] es el código de la
/// respuesta (404, 422, 500…) o null si ni siquiera hubo respuesta (sin
/// conexión o tiempo agotado).
class ServidorException extends AppException {
  final int? codigoHttp;

  const ServidorException(String mensaje, {this.codigoHttp, Object? causa})
      : super(mensaje, causa);

  /// true si el servidor no respondió (no hay red, URL equivocada o tardó
  /// demasiado): conviene dejar la entrada pendiente y reintentar después.
  bool get sinRespuesta => codigoHttp == null;

  /// true si el servidor rechazó los datos y volver a mandar lo mismo no
  /// sirve: 409 (el uuid es de una huella de otro usuario) o 422 (datos no
  /// válidos). Esos envíos pasan a "error" sin esperar 3 intentos (RN06).
  bool get rechazoDefinitivo => codigoHttp == 409 || codigoHttp == 422;
}
