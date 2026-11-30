// Abre la base SQLite de la app una sola vez y crea o migra su esquema (versión 1 a 2).

import 'package:path/path.dart' as p;
import 'package:sqflite/sqflite.dart';
import 'package:uuid/uuid.dart';

class DiarioDatabase {
  DiarioDatabase({this.fabrica, this.ruta});

  static const nombreArchivo = 'huellas.db';
  static const version = 2;

  static const tablaEntradas = 'entradas';
  static const tablaAlbumes = 'albumes';
  static const tablaEtiquetas = 'etiquetas';
  static const tablaEntradaEtiquetas = 'entrada_etiquetas';

  final DatabaseFactory? fabrica;
  final String? ruta;
  Database? _db;

  Future<Database> get database async => _db ??= await _abrir();

  Future<Database> _abrir() async {
    final fabricaUsada = fabrica ?? databaseFactory;
    final rutaUsada = ruta ?? p.join(await fabricaUsada.getDatabasesPath(), nombreArchivo);
    return fabricaUsada.openDatabase(
      rutaUsada,
      options: OpenDatabaseOptions(
        version: version,
        onConfigure: _configurar,
        onCreate: _crear,
        onUpgrade: _migrar,
      ),
    );
  }

  Future<void> _configurar(Database db) async {
    await db.execute('PRAGMA foreign_keys = ON');
  }

  Future<void> _crear(Database db, int version) async {
    await _crearTablaAlbumes(db);
    await db.execute('''
      CREATE TABLE $tablaEntradas (
        id             INTEGER PRIMARY KEY AUTOINCREMENT,
        uuid           TEXT    NOT NULL,
        titulo         TEXT    NOT NULL,
        contenido      TEXT    NOT NULL,
        fecha          TEXT    NOT NULL,
        foto           TEXT,
        latitud        REAL,
        longitud       REAL,
        precision      REAL,
        animo          TEXT    NOT NULL DEFAULT 'neutral',
        dictado        INTEGER NOT NULL DEFAULT 0,
        calificacion   INTEGER NOT NULL DEFAULT 5,
        compartida     INTEGER NOT NULL DEFAULT 0,
        album_id       INTEGER REFERENCES $tablaAlbumes(id) ON DELETE SET NULL,
        estado_sync    TEXT    NOT NULL DEFAULT 'local',
        remote_id      INTEGER,
        intentos_sync  INTEGER NOT NULL DEFAULT 0
      )
    ''');
    await db.execute(
        'CREATE INDEX idx_entradas_fecha ON $tablaEntradas (fecha DESC)');
    await _crearIndicesV2(db);
    await _crearTablasEtiquetas(db);
  }

  Future<void> _migrar(Database db, int versionAnterior, int versionNueva) async {
    if (versionAnterior < 2) await _migrarDe1a2(db);
  }

  Future<void> _migrarDe1a2(Database db) async {
    await _crearTablaAlbumes(db);

    const columnasNuevas = [
      "uuid TEXT NOT NULL DEFAULT ''",
      'calificacion INTEGER NOT NULL DEFAULT 5',
      'compartida INTEGER NOT NULL DEFAULT 0',
      'album_id INTEGER REFERENCES $tablaAlbumes(id) ON DELETE SET NULL',
      "estado_sync TEXT NOT NULL DEFAULT 'local'",
      'remote_id INTEGER',
      'intentos_sync INTEGER NOT NULL DEFAULT 0',
    ];
    for (final columna in columnasNuevas) {
      await db.execute('ALTER TABLE $tablaEntradas ADD COLUMN $columna');
    }

    final filas = await db.query(tablaEntradas, columns: ['id']);
    final lote = db.batch();
    for (final fila in filas) {
      lote.update(tablaEntradas, {'uuid': const Uuid().v4()},
          where: 'id = ?', whereArgs: [fila['id']]);
    }
    await lote.commit(noResult: true);

    await _crearIndicesV2(db);
    await _crearTablasEtiquetas(db);
  }

  Future<void> _crearTablaAlbumes(Database db) => db.execute('''
        CREATE TABLE $tablaAlbumes (
          id           INTEGER PRIMARY KEY AUTOINCREMENT,
          nombre       TEXT    NOT NULL UNIQUE COLLATE NOCASE,
          descripcion  TEXT,
          creado_en    TEXT    NOT NULL
        )
      ''');

  Future<void> _crearIndicesV2(Database db) async {
    await db.execute(
        'CREATE UNIQUE INDEX idx_entradas_uuid ON $tablaEntradas (uuid)');
    await db.execute(
        'CREATE INDEX idx_entradas_album ON $tablaEntradas (album_id)');
  }

  Future<void> _crearTablasEtiquetas(Database db) async {
    await db.execute('''
      CREATE TABLE $tablaEtiquetas (
        id      INTEGER PRIMARY KEY AUTOINCREMENT,
        nombre  TEXT    NOT NULL UNIQUE COLLATE NOCASE
      )
    ''');
    await db.execute('''
      CREATE TABLE $tablaEntradaEtiquetas (
        entrada_id   INTEGER NOT NULL REFERENCES $tablaEntradas(id) ON DELETE CASCADE,
        etiqueta_id  INTEGER NOT NULL REFERENCES $tablaEtiquetas(id) ON DELETE CASCADE,
        PRIMARY KEY (entrada_id, etiqueta_id)
      )
    ''');
  }

  Future<void> cerrar() async {
    await _db?.close();
    _db = null;
  }
}
