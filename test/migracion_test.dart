import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:huellas/data/datasources/diario_database.dart';
import 'package:huellas/data/repositories/album_repository_sqlite.dart';
import 'package:huellas/data/repositories/diario_repository_sqlite.dart';
import 'package:huellas/domain/models/entrada_diario.dart';
import 'package:path/path.dart' as p;
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import 'helpers/dobles.dart';

/// Esquema exacto de la versión 1 (app del Parcial 2), para simular un
/// teléfono que ya tenía entradas guardadas antes de actualizar la app.
const _esquemaV1 = '''
  CREATE TABLE entradas (
    id         INTEGER PRIMARY KEY AUTOINCREMENT,
    titulo     TEXT    NOT NULL,
    contenido  TEXT    NOT NULL,
    fecha      TEXT    NOT NULL,
    foto       TEXT,
    latitud    REAL,
    longitud   REAL,
    precision  REAL,
    animo      TEXT    NOT NULL DEFAULT 'neutral',
    dictado    INTEGER NOT NULL DEFAULT 0
  )
''';

void main() {
  late Directory carpeta;
  late String ruta;

  setUp(() async {
    sqfliteFfiInit();
    carpeta = await Directory.systemTemp.createTemp('huellas_migracion');
    ruta = p.join(carpeta.path, 'huellas.db');

    // 1. Base v1 con 2 entradas, como la dejaba la app del Parcial 2.
    final v1 = await databaseFactoryFfi.openDatabase(
      ruta,
      options: OpenDatabaseOptions(
        version: 1,
        onCreate: (db, _) async {
          await db.execute(_esquemaV1);
          await db.execute('CREATE INDEX idx_entradas_fecha ON entradas (fecha DESC)');
        },
      ),
    );
    await v1.insert('entradas', {
      'titulo': 'Cenote',
      'contenido': 'Fuimos a nadar.',
      'fecha': '2026-11-10T10:00:00.000',
      'foto': 'foto_1.jpg',
      'latitud': 20.6896,
      'longitud': -88.2017,
      'precision': 10.0,
      'animo': 'feliz',
      'dictado': 1,
    });
    await v1.insert('entradas', {
      'titulo': 'Examen',
      'contenido': 'Estudié toda la noche.',
      'fecha': '2026-11-12T22:00:00.000',
      'animo': 'cansado',
    });
    await v1.close();
  });

  tearDown(() async {
    await carpeta.delete(recursive: true);
  });

  test('al abrir con la versión 2 se conservan las entradas (RNF10)', () async {
    final fuente = DiarioDatabase(fabrica: databaseFactoryFfi, ruta: ruta);
    final repo = DiarioRepositorySqlite(fuente, MediaFalsa());

    final entradas = await repo.obtenerTodas();

    expect(await (await fuente.database).getVersion(), 2);
    expect(entradas, hasLength(2));
    // Siguen ordenadas por fecha (la más reciente primero) y con sus datos.
    expect(entradas.map((e) => e.titulo), ['Examen', 'Cenote']);
    final cenote = entradas.last;
    expect(cenote.foto, 'foto_1.jpg');
    expect(cenote.latitud, 20.6896);
    expect(cenote.animo, EstadoAnimo.feliz);
    expect(cenote.dictado, isTrue);
    await fuente.cerrar();
  });

  test('cada entrada vieja recibe un uuid único y los valores por omisión', () async {
    final fuente = DiarioDatabase(fabrica: databaseFactoryFfi, ruta: ruta);
    final entradas = await DiarioRepositorySqlite(fuente, MediaFalsa()).obtenerTodas();

    final patronUuid = RegExp(
        r'^[0-9a-f]{8}-[0-9a-f]{4}-4[0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}$');
    for (final e in entradas) {
      expect(e.uuid, matches(patronUuid));
      expect(e.calificacion, 5);
      expect(e.compartida, isFalse);
      expect(e.estadoSync, EstadoSync.local);
      expect(e.albumId, isNull);
      expect(e.remoteId, isNull);
      expect(e.intentosSync, 0);
      expect(e.etiquetas, isEmpty);
    }
    expect(entradas[0].uuid, isNot(entradas[1].uuid));

    // El índice único impide repetir un uuid.
    final db = await fuente.database;
    expect(
      () => db.insert('entradas', {
        'uuid': entradas[0].uuid,
        'titulo': 'Copia',
        'contenido': 'x',
        'fecha': '2026-11-13T10:00:00.000',
      }),
      throwsA(isA<DatabaseException>()),
    );
    await fuente.cerrar();
  });

  test('en la base migrada funcionan álbumes, etiquetas y RN11', () async {
    final fuente = DiarioDatabase(fabrica: databaseFactoryFfi, ruta: ruta);
    final repo = DiarioRepositorySqlite(fuente, MediaFalsa());
    final albumes = AlbumRepositorySqlite(fuente);

    final viaje = await albumes.crear('Viaje');
    final cenote = (await repo.obtenerTodas()).last;
    await repo.guardar(cenote.copyWith(albumId: viaje.id));
    expect((await repo.obtenerPorId(cenote.id!))!.albumId, viaje.id);

    // La llave foránea agregada con ALTER TABLE también aplica ON DELETE SET
    // NULL aunque se borre el álbum directamente con SQL.
    final db = await fuente.database;
    await db.delete('albumes', where: 'id = ?', whereArgs: [viaje.id]);
    final despues = await repo.obtenerPorId(cenote.id!);
    expect(despues, isNotNull);
    expect(despues!.albumId, isNull);
    await fuente.cerrar();
  });

  test('una instalación nueva crea directamente la versión 2', () async {
    final nueva = baseDePrueba(carpeta, 'nueva.db');
    final db = await nueva.database;
    expect(await db.getVersion(), 2);
    final tablas = await db.rawQuery(
        "SELECT name FROM sqlite_master WHERE type = 'table' ORDER BY name");
    expect(tablas.map((t) => t['name']),
        containsAll(['albumes', 'entradas', 'etiquetas', 'entrada_etiquetas']));
    await nueva.cerrar();
  });
}
