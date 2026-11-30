// Modelo de etiqueta libre que el usuario pone a sus entradas.

class Etiqueta {
  final int? id;
  final String nombre;

  const Etiqueta({this.id, required this.nombre});

  Map<String, Object?> toMap() => {
        if (id != null) 'id': id,
        'nombre': nombre,
      };

  factory Etiqueta.fromMap(Map<String, Object?> map) => Etiqueta(
        id: map['id'] as int?,
        nombre: (map['nombre'] as String?) ?? '',
      );

  @override
  bool operator ==(Object other) =>
      other is Etiqueta && other.id == id && other.nombre == nombre;

  @override
  int get hashCode => Object.hash(id, nombre);

  @override
  String toString() => 'Etiqueta($id, $nombre)';
}
