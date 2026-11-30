import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:huellas/data/datasources/diario_database.dart';
import 'package:path/path.dart' as p;
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

/// Pruebas extra de la migración de SQLite 1 -> 2 (RNF10): se revisa fila por
/// fila que no cambie ningún dato viejo, que las llaves foráneas queden
/// activas y que una migración que falla no deje la base a medias.

/// Esquema exacto de la versión 1 (app del Parcial 2).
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

/// Crea una base v1 con [cantidad] entradas variadas (con foto, sin foto,
/// con foto vacía, con y sin GPS) y regresa sus filas tal como quedaron.
Future<List<Map<String, Object?>>> _crearBaseV1(String ruta, int cantidad) async {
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
  const animos = ['feliz', 'tranquilo', 'neutral', 'cansado', 'triste'];
  for (var i = 0; i < cantidad; i++) {
    await v1.insert('entradas', {
      'titulo': 'Día $i en Mérida «ñ»',
      'contenido': 'Texto $i\ncon salto de línea',
      'fecha': DateTime(2026, 1, 1).add(Duration(hours: i * 7)).toIso8601String(),
      'foto': switch (i % 3) { 0 => 'foto_$i.jpg', 1 => null, _ => '' },
      'latitud': i.isEven ? 20.967370 + i : null,
      'longitud': i.isEven ? -89.592586 : null,
      'precision': i.isEven ? 5.5 : null,
      'animo': animos[i % animos.length],
      'dictado': i % 2,
    });
  }
  final filas = await v1.query('entradas', orderBy: 'id');
  await v1.close();
  return filas;
}

void main() {
  late Directory carpeta;
  late String ruta;

  setUp(() async {
    sqfliteFfiInit();
    carpeta = await Directory.systemTemp.createTemp('huellas_integridad');
    ruta = p.join(carpeta.path, 'huellas.db');
  });

  tearDown(() async {
    await carpeta.delete(recursive: true);
  });

  test('la migración no cambia ningún dato viejo y deja las llaves foráneas activas', () async {
    final antes = await _crearBaseV1(ruta, 40);

    final fuente = DiarioDatabase(fabrica: databaseFactoryFfi, ruta: ruta);
    // Al arrancar, la lista y el reenvío automático piden la base al mismo
    // tiempo: debe abrirse (y migrarse) una sola vez.
    final abiertas = await Future.wait([fuente.database, fuente.database]);
    expect(identical(abiertas[0], abiertas[1]), isTrue);
    final db = abiertas.first;

    expect(await db.getVersion(), 2);
    final despues = await db.query('entradas', orderBy: 'id');
    expect(despues, hasLength(antes.length));
    for (var i = 0; i < antes.length; i++) {
      for (final columna in antes[i].keys) {
        expect(despues[i][columna], antes[i][columna],
            reason: 'Cambió la columna $columna de la entrada ${antes[i]['id']}');
      }
    }
    // Un uuid distinto y no vacío por entrada.
    final uuids = despues.map((f) => f['uuid'] as String).toSet();
    expect(uuids, hasLength(antes.length));
    expect(uuids.contains(''), isFalse);

    expect((await db.rawQuery('PRAGMA foreign_keys')).single['foreign_keys'], 1);
    expect(await db.rawQuery('PRAGMA foreign_key_check'), isEmpty);
    expect((await db.rawQuery('PRAGMA integrity_check')).single.values.single, 'ok');
    await fuente.cerrar();
  });

  test('si la migración falla a la mitad, la base v1 queda como estaba', () async {
    await _crearBaseV1(ruta, 3);
    // Se provoca un fallo al final de la migración: ya existe una tabla
    // "etiquetas", así que el CREATE TABLE de la versión 2 falla.
    final sinVersion = await databaseFactoryFfi.openDatabase(ruta);
    await sinVersion.execute('CREATE TABLE etiquetas (x INTEGER)');
    await sinVersion.close();

    final fuente = DiarioDatabase(fabrica: databaseFactoryFfi, ruta: ruta);
    await expectLater(fuente.database, throwsA(isA<DatabaseException>()));

    // sqflite corre onUpgrade dentro de una transacción: se deshace todo.
    final revisar = await databaseFactoryFfi.openDatabase(ruta);
    expect(await revisar.getVersion(), 1);
    final columnas = (await revisar.rawQuery('PRAGMA table_info(entradas)'))
        .map((c) => c['name'])
        .toList();
    expect(columnas, isNot(contains('uuid')));
    expect(await revisar.query('entradas'), hasLength(3));
    await revisar.close();
  });
}
