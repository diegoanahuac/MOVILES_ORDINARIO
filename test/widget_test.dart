// Pruebas unitarias del modelo EntradaDiario (serialización y copyWith) y del enum EstadoSync.
import 'package:flutter_test/flutter_test.dart';
import 'package:huellas/domain/models/entrada_diario.dart';
import 'package:huellas/domain/models/etiqueta.dart';

void main() {
  EntradaDiario ejemplo() => EntradaDiario(
        id: 7,
        uuid: '6f1c2b3a-1111-4222-8333-444455556666',
        titulo: 'Cenote',
        contenido: 'Fuimos a nadar.',
        fecha: DateTime(2026, 11, 17, 10, 30),
        foto: 'foto_1.jpg',
        latitud: 21.0446,
        longitud: -89.6427,
        precision: 12.5,
        animo: EstadoAnimo.feliz,
        dictado: true,
        calificacion: 9,
        compartida: true,
        albumId: 3,
        estadoSync: EstadoSync.pendiente,
        remoteId: 41,
        intentosSync: 2,
        etiquetas: const [Etiqueta(id: 1, nombre: 'viaje')],
      );

  group('EntradaDiario', () {
    test('se serializa y deserializa sin perder datos', () {
      final original = ejemplo();
      final copia = EntradaDiario.fromMap(original.toMap());
      expect(copia.toMap(), original.toMap());
      expect(copia.tieneUbicacion, isTrue);
      expect(copia.tieneFoto, isTrue);
      expect(copia.heroTag, 'foto-entrada-7');
      expect(copia.estadoSync, EstadoSync.pendiente);
      expect(copia.compartida, isTrue);
    });

    test('toMap usa los nombres de columna de SQLite y no incluye etiquetas', () {
      final mapa = ejemplo().toMap();
      expect(mapa['uuid'], '6f1c2b3a-1111-4222-8333-444455556666');
      expect(mapa['calificacion'], 9);
      expect(mapa['compartida'], 1);
      expect(mapa['album_id'], 3);
      expect(mapa['estado_sync'], 'pendiente');
      expect(mapa['remote_id'], 41);
      expect(mapa['intentos_sync'], 2);
      expect(mapa.containsKey('etiquetas'), isFalse);
    });

    test('fromMap recibe las etiquetas aparte', () {
      final e = EntradaDiario.fromMap(ejemplo().toMap(),
          etiquetas: const [Etiqueta(id: 2, nombre: 'familia')]);
      expect(e.etiquetas.single.nombre, 'familia');
    });

    test('usa valores por omisión si faltan columnas nuevas o el ánimo no existe', () {
      final e = EntradaDiario.fromMap({
        'uuid': 'abc',
        'titulo': 'x',
        'contenido': 'y',
        'fecha': '2026-11-17T10:00:00.000',
        'animo': 'desconocido',
      });
      expect(e.animo, EstadoAnimo.neutral);
      expect(e.tieneUbicacion, isFalse);
      expect(e.calificacion, 5);
      expect(e.compartida, isFalse);
      expect(e.estadoSync, EstadoSync.local);
      expect(e.intentosSync, 0);
      expect(e.etiquetas, isEmpty);
    });

    test('lanza FormatException si falta la fecha o el uuid', () {
      expect(() => EntradaDiario.fromMap({'uuid': 'abc', 'titulo': 'x'}),
          throwsA(isA<FormatException>()));
      expect(
          () => EntradaDiario.fromMap({'titulo': 'x', 'fecha': '2026-11-17T10:00:00.000'}),
          throwsA(isA<FormatException>()));
    });

    test('copyWith cambia sólo los campos indicados', () {
      final original = ejemplo();
      final cambiada = original.copyWith(
        estadoSync: EstadoSync.sincronizada,
        remoteId: 99,
        intentosSync: 0,
        latitud: 21.045,
      );
      expect(cambiada.estadoSync, EstadoSync.sincronizada);
      expect(cambiada.remoteId, 99);
      expect(cambiada.intentosSync, 0);
      expect(cambiada.latitud, 21.045);
      expect(cambiada.id, original.id);
      expect(cambiada.uuid, original.uuid);
      expect(cambiada.titulo, original.titulo);
      expect(cambiada.calificacion, original.calificacion);
      expect(cambiada.albumId, original.albumId);
      expect(cambiada.etiquetas, original.etiquetas);
    });
  });

  group('EstadoSync', () {
    test('se recupera por nombre y "local" es el valor por omisión', () {
      expect(EstadoSync.desdeNombre('error'), EstadoSync.error);
      expect(EstadoSync.desdeNombre(null), EstadoSync.local);
      expect(EstadoSync.desdeNombre('otro'), EstadoSync.local);
    });

    test('sólo pendiente y error se pueden reintentar', () {
      expect(EstadoSync.pendiente.sePuedeReintentar, isTrue);
      expect(EstadoSync.error.sePuedeReintentar, isTrue);
      expect(EstadoSync.local.sePuedeReintentar, isFalse);
      expect(EstadoSync.sincronizada.sePuedeReintentar, isFalse);
    });
  });
}
