// Modelo de álbum y del resumen que muestra la cuadrícula (cantidad de entradas y foto de portada).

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

class AlbumResumen {
  final Album album;
  final int cantidad;

  final String? fotoPortada;

  const AlbumResumen({
    required this.album,
    required this.cantidad,
    this.fotoPortada,
  });
}
