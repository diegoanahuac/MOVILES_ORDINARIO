// Modelos de una huella compartida en el servidor y de una página de huellas, leídos desde JSON.

import 'entrada_diario.dart';

class HuellaCompartida {
  final int id;
  final String uuidCliente;
  final int usuarioId;
  final String alias;
  final String titulo;
  final String contenido;
  final DateTime fecha;

  final double? latitud;
  final double? longitud;

  final EstadoAnimo animo;
  final int calificacion;
  final DateTime creadoEn;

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

  factory HuellaCompartida.fromJson(Map<String, dynamic> json) {
    try {
      return HuellaCompartida(
        id: json['id'] as int,
        uuidCliente: json['uuid_cliente'] as String,
        usuarioId: json['usuario_id'] as int,
        alias: json['alias'] as String,
        titulo: json['titulo'] as String,
        contenido: json['contenido'] as String,
        fecha: DateTime.parse(json['fecha'] as String).toLocal(),
        latitud: (json['latitud'] as num?)?.toDouble(),
        longitud: (json['longitud'] as num?)?.toDouble(),
        animo: EstadoAnimo.desdeNombre(json['animo'] as String?),
        calificacion: json['calificacion'] as int,
        creadoEn: DateTime.parse(json['creado_en'] as String).toLocal(),
        fotoUrl: json['foto_url'] as String?,
      );
    } on TypeError catch (e) {
      throw FormatException('La huella del servidor no tiene el formato esperado: $e');
    }
  }
}

class PaginaHuellas {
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
