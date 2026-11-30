import 'package:path/path.dart' as p;
import 'package:sqflite/sqflite.dart';
import 'package:uuid/uuid.dart';

/// Fuente de datos local: abre (una sola vez) la base SQLite de la app.
///
/// Responsabilidad única: crear o migrar el esquema y entregar la conexión.
///
/// Versiones del esquema:
/// - 1 (Parcial 2): sólo la tabla `entradas`.
/// - 2 (Proyecto Final): álbumes, etiquetas y columnas para compartir.
///   La migración de 1 a 2 conserva las entradas que ya existen (RNF10).
class DiarioDatabase {
  /// [fabrica] y [ruta] sólo se cambian en las pruebas (SQLite en la Mac con
  /// sqflite_common_ffi); en la app se usa la base normal del teléfono.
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

  /// SQLite trae las llaves foráneas apagadas: se encienden en cada conexión
  /// para que funcionen ON DELETE CASCADE y ON DELETE SET NULL.
  Future<void> _configurar(Database db) async {
    await db.execute('PRAGMA foreign_keys = ON');
  }

  /// Instalación nueva: se crea directamente el esquema de la versión 2.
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

  /// Actualización de la app: se migra paso a paso desde la versión instalada.
  Future<void> _migrar(Database db, int versionAnterior, int versionNueva) async {
    if (versionAnterior < 2) await _migrarDe1a2(db);
  }

  /// De la versión 1 a la 2 sin perder entradas (RNF10).
  ///
  /// ALTER TABLE ADD COLUMN agrega las columnas nuevas a la tabla existente:
  /// las filas viejas reciben el valor por omisión (calificación 5, no
  /// compartida, estado "local"). El uuid no puede tener un valor fijo porque
  /// debe ser único, así que se genera uno por cada entrada existente.
  ///
  /// Diferencia con una instalación nueva: aquí uuid queda con DEFAULT ''
  /// porque SQLite no deja agregar una columna NOT NULL sin valor por omisión.
  /// Ese '' nunca se queda guardado: justo después cada fila recibe su UUID, y
  /// DiarioRepositorySqlite.guardar rechaza una entrada sin uuid.
  Future<void> _migrarDe1a2(Database db) async {
    await _crearTablaAlbumes(db);

    const columnasNuevas = [
      "uuid TEXT NOT NULL DEFAULT ''",
      'calificacion INTEGER NOT NULL DEFAULT 5',
      'compartida INTEGER NOT NULL DEFAULT 0',
      // SQLite permite agregar una llave foránea con ALTER TABLE si su valor
      // por omisión es NULL. Además AlbumRepository pone album_id = NULL antes
      // de borrar un álbum, así RN11 se cumple en cualquier caso.
      'album_id INTEGER REFERENCES $tablaAlbumes(id) ON DELETE SET NULL',
      "estado_sync TEXT NOT NULL DEFAULT 'local'",
      'remote_id INTEGER',
      'intentos_sync INTEGER NOT NULL DEFAULT 0',
    ];
    for (final columna in columnasNuevas) {
      await db.execute('ALTER TABLE $tablaEntradas ADD COLUMN $columna');
    }

    // Un UUID v4 distinto para cada entrada que ya existía.
    final filas = await db.query(tablaEntradas, columns: ['id']);
    final lote = db.batch();
    for (final fila in filas) {
      lote.update(tablaEntradas, {'uuid': const Uuid().v4()},
          where: 'id = ?', whereArgs: [fila['id']]);
    }
    await lote.commit(noResult: true);

    // El índice único se crea al final, cuando todos los uuid ya son distintos.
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
    // Tabla de relación muchos a muchos. Si se borra una entrada o una
    // etiqueta, sus filas aquí se borran solas (ON DELETE CASCADE).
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
