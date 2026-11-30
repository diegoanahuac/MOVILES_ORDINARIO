import 'etiqueta.dart';

/// Modelo de dominio: una entrada del diario.
///
/// Es inmutable y no depende de Flutter ni de SQLite. La capa de datos lo
/// convierte a/desde un mapa (columnas de SQLite) con [toMap] y
/// [EntradaDiario.fromMap].
class EntradaDiario {
  final int? id;

  /// Identificador único generado en el teléfono (UUID v4). El servidor lo usa
  /// para no registrar dos veces la misma entrada (RN13).
  final String uuid;

  final String titulo;
  final String contenido;
  final DateTime fecha;

  /// Nombre del archivo de la foto dentro de la carpeta de documentos de la app.
  /// Se guarda sólo el nombre (no la ruta completa) porque en iOS la ruta del
  /// contenedor cambia entre instalaciones y actualizaciones.
  final String? foto;

  final double? latitud;
  final double? longitud;

  /// Precisión del GPS en metros al momento de guardar.
  final double? precision;

  final EstadoAnimo animo;

  /// Indica si el texto se dictó (total o parcialmente) con el micrófono.
  final bool dictado;

  /// Calificación del día, de 1 a 10 (RN02).
  final int calificacion;

  /// Si el usuario activó "Compartir esta huella". Sólo estas entradas salen
  /// del teléfono (RN04, RNF03).
  final bool compartida;

  /// Álbum al que pertenece, o null si está "sin álbum".
  final int? albumId;

  /// En qué va el envío al servidor (sólo importa si [compartida] es true).
  final EstadoSync estadoSync;

  /// Id de la huella en el servidor, cuando ya se registró.
  final int? remoteId;

  /// Cuántas veces seguidas ha fallado el envío (RN06).
  final int intentosSync;

  /// Etiquetas de la entrada. No es una columna de `entradas`: vive en la
  /// tabla de relación `entrada_etiquetas` y la llena el repositorio.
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

  /// Etiqueta única para la animación Hero entre lista y detalle.
  String get heroTag => 'foto-entrada-$id';

  /// Copia la entrada cambiando sólo los campos indicados.
  /// Nota: un campo que se pasa como null conserva su valor anterior.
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

  /// Serialización a mapa (columnas de la tabla `entradas`). Las etiquetas no
  /// van aquí porque se guardan en otra tabla.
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

  /// Deserialización desde un mapa. Lanza [FormatException] si los datos
  /// obligatorios (fecha y uuid) no tienen el formato esperado.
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

/// Cómo se sintió el usuario ese día. Sirve para filtrar y dar color a la lista.
/// El nombre del valor (feliz, tranquilo...) es el mismo que usa el servidor.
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

/// Estado del envío de una entrada al servidor (columna `estado_sync`).
///
/// El ícono sugerido para cada estado está en
/// `presentation/widgets/estado_sync_icono.dart` (el dominio no depende de
/// Flutter); aquí sólo va un emoji, igual que en [EstadoAnimo].
enum EstadoSync {
  /// No se comparte: nunca sale del teléfono.
  local('Sólo en tu teléfono', '📱'),

  /// Se debe enviar; todavía no se logra (sin conexión o falló menos de 3 veces).
  pendiente('Pendiente de enviar', '⏳'),

  /// Ya está registrada en el servidor.
  sincronizada('Compartida', '✅'),

  /// Falló 3 veces; espera a que el usuario reintente (RN06).
  error('Error al enviar', '⚠️');

  const EstadoSync(this.etiqueta, this.emoji);
  final String etiqueta;
  final String emoji;

  /// Si conviene mostrar el botón "Reintentar".
  bool get sePuedeReintentar =>
      this == EstadoSync.pendiente || this == EstadoSync.error;

  static EstadoSync desdeNombre(String? nombre) => EstadoSync.values
      .firstWhere((e) => e.name == nombre, orElse: () => EstadoSync.local);
}
