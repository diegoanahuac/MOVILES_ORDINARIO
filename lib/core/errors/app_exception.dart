// Errores controlados de la app (general, permiso denegado y servidor) con mensajes para el usuario.

class AppException implements Exception {
  final String mensaje;
  final Object? causa;

  const AppException(this.mensaje, [this.causa]);

  @override
  String toString() =>
      causa == null ? 'AppException: $mensaje' : 'AppException: $mensaje ($causa)';
}

class PermisoDenegadoException extends AppException {
  const PermisoDenegadoException(super.mensaje, [super.causa]);
}

class ServidorException extends AppException {
  final int? codigoHttp;

  const ServidorException(String mensaje, {this.codigoHttp, Object? causa})
      : super(mensaje, causa);

  bool get sinRespuesta => codigoHttp == null;

  bool get rechazoDefinitivo => codigoHttp == 409 || codigoHttp == 422;
}
