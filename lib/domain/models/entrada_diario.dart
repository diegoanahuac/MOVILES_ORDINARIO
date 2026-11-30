// Modelo inmutable de una entrada del diario, su conversión a/desde SQLite y los estados de ánimo y envío.

import 'etiqueta.dart';

class EntradaDiario {
  final int? id;

  final String uuid;

  final String titulo;
  final String contenido;
  final DateTime fecha;

  final String? foto;

  final double? latitud;
  final double? longitud;

  final double? precision;

  final EstadoAnimo animo;

  final bool dictado;

  final int calificacion;

  final bool compartida;

  final int? albumId;

  final EstadoSync estadoSync;

  final int? remoteId;

  final int intentosSync;

  final List<Etiqueta> etiquetas;

  const EntradaDiario({
    this.id,
    required this.uuid,
    required this.titulo,
    required this.contenido,
    required this.fecha,
    this.foto,
    this.latitud,
    this.longitud,
    this.precision,
    this.animo = EstadoAnimo.neutral,
    this.dictado = false,
    this.calificacion = 5,
    this.compartida = false,
    this.albumId,
    this.estadoSync = EstadoSync.local,
    this.remoteId,
    this.intentosSync = 0,
    this.etiquetas = const [],
  });

  bool get tieneUbicacion => latitud != null && longitud != null;
  bool get tieneFoto => foto != null && foto!.isNotEmpty;

  String get heroTag => 'foto-entrada-$id';

  EntradaDiario copyWith({
    int? id,
    String? uuid,
    String? titulo,
    String? contenido,
    DateTime? fecha,
    String? foto,
    double? latitud,
    double? longitud,
    double? precision,
    EstadoAnimo? animo,
    bool? dictado,
    int? calificacion,
    bool? compartida,
    int? albumId,
    EstadoSync? estadoSync,
    int? remoteId,
    int? intentosSync,
    List<Etiqueta>? etiquetas,
  }) =>
      EntradaDiario(
        id: id ?? this.id,
        uuid: uuid ?? this.uuid,
        titulo: titulo ?? this.titulo,
        contenido: contenido ?? this.contenido,
        fecha: fecha ?? this.fecha,
        foto: foto ?? this.foto,
        latitud: latitud ?? this.latitud,
        longitud: longitud ?? this.longitud,
        precision: precision ?? this.precision,
        animo: animo ?? this.animo,
        dictado: dictado ?? this.dictado,
        calificacion: calificacion ?? this.calificacion,
        compartida: compartida ?? this.compartida,
        albumId: albumId ?? this.albumId,
        estadoSync: estadoSync ?? this.estadoSync,
        remoteId: remoteId ?? this.remoteId,
        intentosSync: intentosSync ?? this.intentosSync,
        etiquetas: etiquetas ?? this.etiquetas,
      );

  Map<String, Object?> toMap() => {
        if (id != null) 'id': id,
        'uuid': uuid,
        'titulo': titulo,
        'contenido': contenido,
        'fecha': fecha.toIso8601String(),
        'foto': foto,
        'latitud': latitud,
        'longitud': longitud,
        'precision': precision,
        'animo': animo.name,
        'dictado': dictado ? 1 : 0,
        'calificacion': calificacion,
        'compartida': compartida ? 1 : 0,
        'album_id': albumId,
        'estado_sync': estadoSync.name,
        'remote_id': remoteId,
        'intentos_sync': intentosSync,
      };

  factory EntradaDiario.fromMap(
    Map<String, Object?> map, {
    List<Etiqueta> etiquetas = const [],
  }) {
    final fechaTexto = map['fecha'];
    if (fechaTexto is! String) {
      throw const FormatException('La entrada no tiene una fecha válida');
    }
    final uuid = map['uuid'];
    if (uuid is! String || uuid.isEmpty) {
      throw const FormatException('La entrada no tiene identificador (uuid)');
    }
    return EntradaDiario(
      id: map['id'] as int?,
      uuid: uuid,
      titulo: (map['titulo'] as String?) ?? '',
      contenido: (map['contenido'] as String?) ?? '',
      fecha: DateTime.parse(fechaTexto),
      foto: map['foto'] as String?,
      latitud: (map['latitud'] as num?)?.toDouble(),
      longitud: (map['longitud'] as num?)?.toDouble(),
      precision: (map['precision'] as num?)?.toDouble(),
      animo: EstadoAnimo.desdeNombre(map['animo'] as String?),
      dictado: (map['dictado'] as int? ?? 0) == 1,
      calificacion: (map['calificacion'] as num?)?.toInt() ?? 5,
      compartida: (map['compartida'] as int? ?? 0) == 1,
      albumId: map['album_id'] as int?,
      estadoSync: EstadoSync.desdeNombre(map['estado_sync'] as String?),
      remoteId: map['remote_id'] as int?,
      intentosSync: (map['intentos_sync'] as int?) ?? 0,
      etiquetas: etiquetas,
    );
  }
}

enum EstadoAnimo {
  feliz('Feliz', '😄'),
  tranquilo('Tranquilo', '😌'),
  neutral('Normal', '😐'),
  cansado('Cansado', '😴'),
  triste('Triste', '😔');

  const EstadoAnimo(this.etiqueta, this.emoji);
  final String etiqueta;
  final String emoji;

  static EstadoAnimo desdeNombre(String? nombre) => EstadoAnimo.values
      .firstWhere((e) => e.name == nombre, orElse: () => EstadoAnimo.neutral);
}

enum EstadoSync {
  local('Sólo en tu teléfono', '📱'),

  pendiente('Pendiente de enviar', '⏳'),

  sincronizada('Compartida', '✅'),

  error('Error al enviar', '⚠️');

  const EstadoSync(this.etiqueta, this.emoji);
  final String etiqueta;
  final String emoji;

  bool get sePuedeReintentar =>
      this == EstadoSync.pendiente || this == EstadoSync.error;

  static EstadoSync desdeNombre(String? nombre) => EstadoSync.values
      .firstWhere((e) => e.name == nombre, orElse: () => EstadoSync.local);
}
