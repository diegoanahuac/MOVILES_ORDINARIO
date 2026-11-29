-- =============================================================================
-- Huellas 2.0 · Script de base de datos (PostgreSQL 17)
-- Proyecto Final de Programación de Dispositivos Móviles, Universidad Anáhuac Mayab
--
-- Crea desde cero las tablas del servicio web (RNF08). Se puede ejecutar las
-- veces que haga falta: primero borra las tablas y después las vuelve a crear.
-- ¡Cuidado! Borrar las tablas también borra sus datos.
--
-- Uso (desde la carpeta backend/):
--   psql -h /tmp -p 5433 -U postgres -d huellas_db -v ON_ERROR_STOP=1 -f sql/schema.sql
--
-- Las pruebas automáticas (tests/conftest.py) ejecutan este mismo archivo sobre
-- la base huellas_test, así que cualquier error aquí hace fallar las pruebas.
-- =============================================================================

-- 1. Borrar lo anterior --------------------------------------------------------
-- Se borra en orden inverso a las dependencias (fotos -> huellas -> usuarios).
-- CASCADE elimina también las llaves foráneas que apunten a cada tabla.
DROP TABLE IF EXISTS fotos CASCADE;
DROP TABLE IF EXISTS huellas CASCADE;
DROP TABLE IF EXISTS usuarios CASCADE;


-- 2. Usuarios ------------------------------------------------------------------
-- No hay contraseñas: cada persona se identifica sólo con un alias.
CREATE TABLE usuarios (
    -- GENERATED ALWAYS AS IDENTITY es la forma estándar de SQL para un id
    -- autoincremental (equivale a SERIAL).
    id         INTEGER GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    alias      VARCHAR(20) NOT NULL,
    creado_en  TIMESTAMP   NOT NULL DEFAULT LOCALTIMESTAMP,

    -- RN09: de 3 a 20 letras (sin acentos), números o guion bajo.
    CONSTRAINT usuarios_alias_formato CHECK (alias ~ '^[A-Za-z0-9_]{3,20}$')
);

-- RN09: el alias es único sin distinguir mayúsculas ("Diego" y "diego" son el
-- mismo usuario). Un UNIQUE normal sí distinguiría mayúsculas; por eso se usa
-- un índice único sobre lower(alias).
CREATE UNIQUE INDEX usuarios_alias_unico ON usuarios (lower(alias));


-- 3. Huellas -------------------------------------------------------------------
-- Cada huella es una entrada del diario que el usuario decidió compartir (RN04).
CREATE TABLE huellas (
    id            INTEGER GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    usuario_id    INTEGER      NOT NULL
                  REFERENCES usuarios (id) ON DELETE CASCADE,
    -- RN13: identificador que genera el teléfono. Al ser UNIQUE, reenviar la
    -- misma entrada nunca crea un duplicado.
    uuid_cliente  UUID         NOT NULL UNIQUE,
    titulo        VARCHAR(60)  NOT NULL,
    contenido     TEXT         NOT NULL,
    fecha         TIMESTAMP    NOT NULL,
    -- RN05: la ubicación llega redondeada a 3 decimales (unos 100 m).
    -- NUMERIC(6,3) admite de -999.999 a 999.999; el CHECK la limita al rango real.
    latitud       NUMERIC(6,3),
    longitud      NUMERIC(7,3),
    animo         VARCHAR(10)  NOT NULL,
    calificacion  SMALLINT     NOT NULL,
    creado_en     TIMESTAMP    NOT NULL DEFAULT LOCALTIMESTAMP,

    -- RN01: título de 3 a 60 caracteres (sin contar espacios de los extremos)
    -- y texto no vacío.
    CONSTRAINT huellas_titulo_longitud
        CHECK (char_length(btrim(titulo)) BETWEEN 3 AND 60),
    CONSTRAINT huellas_contenido_no_vacio
        CHECK (btrim(contenido) <> ''),
    -- RN02: la calificación del día es un entero de 1 a 10.
    CONSTRAINT huellas_calificacion_rango
        CHECK (calificacion BETWEEN 1 AND 10),
    -- Coordenadas válidas en la Tierra.
    CONSTRAINT huellas_latitud_rango
        CHECK (latitud BETWEEN -90 AND 90),
    CONSTRAINT huellas_longitud_rango
        CHECK (longitud BETWEEN -180 AND 180),
    -- Latitud y longitud van juntas: las dos o ninguna.
    CONSTRAINT huellas_ubicacion_completa
        CHECK ((latitud IS NULL) = (longitud IS NULL)),
    -- Los mismos estados de ánimo que usa la app.
    CONSTRAINT huellas_animo_valido
        CHECK (animo IN ('feliz', 'tranquilo', 'neutral', 'cansado', 'triste'))
);

-- La pantalla Explorar pide las huellas de la más reciente a la más antigua;
-- este índice evita ordenar toda la tabla en cada consulta.
CREATE INDEX huellas_fecha_idx ON huellas (fecha DESC, id DESC);

-- Para listar o borrar las huellas de un autor sin recorrer toda la tabla.
CREATE INDEX huellas_usuario_idx ON huellas (usuario_id);


-- 4. Fotos ---------------------------------------------------------------------
-- La imagen vive como archivo en la carpeta uploads/ del servidor; aquí sólo se
-- guardan su nombre y sus datos (igual que la app guarda sólo el nombre).
CREATE TABLE fotos (
    id         INTEGER GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    -- UNIQUE: cada huella tiene como máximo una foto.
    -- ON DELETE CASCADE: al borrar la huella se borra también su fila de foto.
    huella_id  INTEGER      NOT NULL UNIQUE
               REFERENCES huellas (id) ON DELETE CASCADE,
    ruta       VARCHAR(100) NOT NULL,
    ancho      INTEGER      NOT NULL,
    alto       INTEGER      NOT NULL,
    bytes      INTEGER      NOT NULL,
    creado_en  TIMESTAMP    NOT NULL DEFAULT LOCALTIMESTAMP,

    -- RN12: el servidor reduce la foto a 800 px de lado mayor y no pasa de 2 MB.
    CONSTRAINT fotos_ancho_rango CHECK (ancho BETWEEN 1 AND 800),
    CONSTRAINT fotos_alto_rango  CHECK (alto  BETWEEN 1 AND 800),
    CONSTRAINT fotos_bytes_rango CHECK (bytes BETWEEN 1 AND 2097152)
);


-- 5. Comentarios (quedan guardados en la base y los muestran pgAdmin y \d+) ----
COMMENT ON TABLE usuarios IS 'Personas que comparten huellas; se identifican sólo con un alias (sin contraseña).';
COMMENT ON COLUMN usuarios.alias IS 'RN09: de 3 a 20 letras, números o guion bajo; único sin distinguir mayúsculas.';
COMMENT ON COLUMN usuarios.creado_en IS 'Fecha y hora local del servidor en que se registró el alias.';

COMMENT ON TABLE huellas IS 'Entradas del diario que su autor decidió compartir (RN04).';
COMMENT ON COLUMN huellas.usuario_id IS 'Autor de la huella; sólo él puede borrarla (RN08).';
COMMENT ON COLUMN huellas.uuid_cliente IS 'RN13: identificador generado en el teléfono; evita registrar dos veces la misma entrada.';
COMMENT ON COLUMN huellas.titulo IS 'RN01: de 3 a 60 caracteres.';
COMMENT ON COLUMN huellas.contenido IS 'RN01: texto de la entrada; no puede ir vacío.';
COMMENT ON COLUMN huellas.fecha IS 'RN03: fecha y hora local del recuerdo; no puede ser posterior a hoy.';
COMMENT ON COLUMN huellas.latitud IS 'RN05: redondeada a 3 decimales (unos 100 m) para no exponer la ubicación exacta.';
COMMENT ON COLUMN huellas.longitud IS 'RN05: redondeada a 3 decimales (unos 100 m) para no exponer la ubicación exacta.';
COMMENT ON COLUMN huellas.animo IS 'Estado de ánimo: feliz, tranquilo, neutral, cansado o triste.';
COMMENT ON COLUMN huellas.calificacion IS 'RN02: calificación del día, entero de 1 a 10.';
COMMENT ON COLUMN huellas.creado_en IS 'Fecha y hora local del servidor en que se recibió la huella.';

COMMENT ON TABLE fotos IS 'Datos de la foto de cada huella; el archivo JPEG está en la carpeta uploads/ del servidor.';
COMMENT ON COLUMN fotos.huella_id IS 'Huella a la que pertenece la foto (una foto por huella).';
COMMENT ON COLUMN fotos.ruta IS 'Nombre del archivo dentro de uploads/: <uuid_cliente>.jpg (nunca el nombre que manda el cliente).';
COMMENT ON COLUMN fotos.ancho IS 'Ancho en píxeles después de reducirla (RN12: máximo 800).';
COMMENT ON COLUMN fotos.alto IS 'Alto en píxeles después de reducirla (RN12: máximo 800).';
COMMENT ON COLUMN fotos.bytes IS 'Tamaño del archivo JPEG guardado, en bytes (RN12: máximo 2 MB).';
COMMENT ON COLUMN fotos.creado_en IS 'Fecha y hora local del servidor en que se guardó la primera foto de la huella (al reemplazarla no cambia).';
