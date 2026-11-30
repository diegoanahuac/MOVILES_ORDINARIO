import 'entrada_diario.dart';

/// Huella que alguien compartió y que vive en el servidor
/// (es el objeto "HuellaSalida" del servicio web).
class HuellaCompartida {
  final int id;
  final String uuidCliente;
  final int usuarioId;
  final String alias;
  final String titulo;
  final String contenido;
  final DateTime fecha;

  /// Coordenadas aproximadas (3 decimales, RN05) o null si no tiene ubicación.
  final double? latitud;
  final double? longitud;

  final EstadoAnimo animo;
  final int calificacion;
  final DateTime creadoEn;

  /// URL absoluta de la foto en el servidor, o null si no tiene foto.
  final String? fotoUrl;

  const HuellaCompartida({
    required this.id,
    required this.uuidCliente,
    required this.usuarioId,
    required this.alias,
    required this.titulo,
    required this.contenido,
    required this.fecha,
    this.latitud,
    this.longitud,
    required this.animo,
    required this.calificacion,
    required this.creadoEn,
    this.fotoUrl,
  });

  bool get tieneUbicacion => latitud != null && longitud != null;
  bool get tieneFoto => fotoUrl != null && fotoUrl!.isNotEmpty;

  /// Convierte el JSON del servidor. Lanza [FormatException] si falta un campo
  /// obligatorio o tiene otro tipo.
  factory HuellaCompartida.fromJson(Map<String, dynamic> json) {
    try {
      return HuellaCompartida(
        id: json['id'] as int,
        uuidCliente: json['uuid_cliente'] as String,
        usuarioId: json['usuario_id'] as int,
        alias: json['alias'] as String,
        titulo: json['titulo'] as String,
        contenido: json['contenido'] as String,
        // toLocal(): si el servidor manda la hora con zona, se muestra en la
        // hora del teléfono; si la manda sin zona, ya es hora local.
        fecha: DateTime.parse(json['fecha'] as String).toLocal(),
        latitud: (json['latitud'] as num?)?.toDouble(),
        longitud: (json['longitud'] as num?)?.toDouble(),
        animo: EstadoAnimo.desdeNombre(json['animo'] as String?),
        calificacion: json['calificacion'] as int,
        creadoEn: DateTime.parse(json['creado_en'] as String).toLocal(),
        fotoUrl: json['foto_url'] as String?,
      );
    } on TypeError catch (e) {
      // Un "as" falló: el JSON no tiene la forma que esperamos.
      throw FormatException('La huella del servidor no tiene el formato esperado: $e');
    }
  }
}

/// Una página de resultados de GET /huellas (paginación con límite y
/// desplazamiento).
class PaginaHuellas {
  /// Cuántas huellas hay en total con el filtro (sin paginar).
  final int total;
  final int limite;
  final int desplazamiento;
  final List<HuellaCompartida> huellas;

  const PaginaHuellas({
    required this.total,
    required this.limite,
    required this.desplazamiento,
    required this.huellas,
  });

  /// Si quedan más huellas por pedir después de esta página.
  bool get hayMas => desplazamiento + huellas.length < total;

  factory PaginaHuellas.fromJson(Map<String, dynamic> json) {
    try {
      final lista = json['huellas'] as List<dynamic>;
      return PaginaHuellas(
        total: json['total'] as int,
        limite: json['limite'] as int,
        desplazamiento: json['desplazamiento'] as int,
        huellas: [
          for (final h in lista) HuellaCompartida.fromJson(h as Map<String, dynamic>),
        ],
      );
    } on TypeError catch (e) {
      throw FormatException('La lista de huellas no tiene el formato esperado: $e');
    }
  }
}
