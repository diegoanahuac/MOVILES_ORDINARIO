-- Huellas 2.0: borra y vuelve a crear las tablas usuarios, huellas y fotos en PostgreSQL 17 (RNF08).

DROP TABLE IF EXISTS fotos CASCADE;
DROP TABLE IF EXISTS huellas CASCADE;
DROP TABLE IF EXISTS usuarios CASCADE;


CREATE TABLE usuarios (
    id         INTEGER GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    alias      VARCHAR(20) NOT NULL,
    creado_en  TIMESTAMP   NOT NULL DEFAULT LOCALTIMESTAMP,

    CONSTRAINT usuarios_alias_formato CHECK (alias ~ '^[A-Za-z0-9_]{3,20}$')
);

CREATE UNIQUE INDEX usuarios_alias_unico ON usuarios (lower(alias));


CREATE TABLE huellas (
    id            INTEGER GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    usuario_id    INTEGER      NOT NULL
                  REFERENCES usuarios (id) ON DELETE CASCADE,
    uuid_cliente  UUID         NOT NULL UNIQUE,
    titulo        VARCHAR(60)  NOT NULL,
    contenido     TEXT         NOT NULL,
    fecha         TIMESTAMP    NOT NULL,
    latitud       NUMERIC(6,3),
    longitud      NUMERIC(7,3),
    animo         VARCHAR(10)  NOT NULL,
    calificacion  SMALLINT     NOT NULL,
    creado_en     TIMESTAMP    NOT NULL DEFAULT LOCALTIMESTAMP,

    CONSTRAINT huellas_titulo_longitud
        CHECK (char_length(btrim(titulo)) BETWEEN 3 AND 60),
    CONSTRAINT huellas_contenido_no_vacio
        CHECK (btrim(contenido) <> ''),
    CONSTRAINT huellas_calificacion_rango
        CHECK (calificacion BETWEEN 1 AND 10),
    CONSTRAINT huellas_latitud_rango
        CHECK (latitud BETWEEN -90 AND 90),
    CONSTRAINT huellas_longitud_rango
        CHECK (longitud BETWEEN -180 AND 180),
    CONSTRAINT huellas_ubicacion_completa
        CHECK ((latitud IS NULL) = (longitud IS NULL)),
    CONSTRAINT huellas_animo_valido
        CHECK (animo IN ('feliz', 'tranquilo', 'neutral', 'cansado', 'triste'))
);

CREATE INDEX huellas_fecha_idx ON huellas (fecha DESC, id DESC);

CREATE INDEX huellas_usuario_idx ON huellas (usuario_id);


CREATE TABLE fotos (
    id         INTEGER GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    huella_id  INTEGER      NOT NULL UNIQUE
               REFERENCES huellas (id) ON DELETE CASCADE,
    ruta       VARCHAR(100) NOT NULL,
    ancho      INTEGER      NOT NULL,
    alto       INTEGER      NOT NULL,
    bytes      INTEGER      NOT NULL,
    creado_en  TIMESTAMP    NOT NULL DEFAULT LOCALTIMESTAMP,

    CONSTRAINT fotos_ancho_rango CHECK (ancho BETWEEN 1 AND 800),
    CONSTRAINT fotos_alto_rango  CHECK (alto  BETWEEN 1 AND 800),
    CONSTRAINT fotos_bytes_rango CHECK (bytes BETWEEN 1 AND 2097152)
);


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
