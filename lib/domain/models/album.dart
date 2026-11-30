/// Álbum para agrupar entradas (por ejemplo "Viaje a Bacalar").
/// Una entrada pertenece a cero o un álbum.
class Album {
  final int? id;
  final String nombre;
  final String? descripcion;
  final DateTime creadoEn;

  const Album({
    this.id,
    required this.nombre,
    this.descripcion,
    required this.creadoEn,
  });

  Map<String, Object?> toMap() => {
        if (id != null) 'id': id,
        'nombre': nombre,
        'descripcion': descripcion,
        'creado_en': creadoEn.toIso8601String(),
      };

  /// Lanza [FormatException] si la fecha de creación no es válida.
  factory Album.fromMap(Map<String, Object?> map) {
    final creado = map['creado_en'];
    if (creado is! String) {
      throw const FormatException('El álbum no tiene una fecha de creación válida');
    }
    return Album(
      id: map['id'] as int?,
      nombre: (map['nombre'] as String?) ?? '',
      descripcion: map['descripcion'] as String?,
      creadoEn: DateTime.parse(creado),
    );
  }
}

/// Lo que muestra la cuadrícula de álbumes: el álbum, cuántas entradas tiene
/// y la foto más reciente para usarla como portada.
class AlbumResumen {
  final Album album;
  final int cantidad;

  /// Nombre del archivo de la foto más reciente del álbum, o null si ninguna
  /// entrada del álbum tiene foto.
  final String? fotoPortada;

  const AlbumResumen({
    required this.album,
    required this.cantidad,
    this.fotoPortada,
  });
}
