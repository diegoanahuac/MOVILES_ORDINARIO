"""Pruebas directas de sql/schema.sql (RNF08).

Aunque la API valida antes, la base de datos también protege las reglas: si
alguien inserta datos con psql o pgAdmin, PostgreSQL los rechaza.
"""

import uuid

import pytest
from sqlalchemy import inspect, text
from sqlalchemy.dialects import postgresql
from sqlalchemy.exc import IntegrityError

from app.database import Base, engine

INSERTAR_HUELLA = """
    INSERT INTO huellas (usuario_id, uuid_cliente, titulo, contenido, fecha,
                         latitud, longitud, animo, calificacion)
    VALUES (:usuario_id, :uuid, :titulo, :contenido, '2026-11-20 10:00',
            :latitud, :longitud, :animo, :calificacion)
"""


def insertar_usuario(alias: str) -> int:
    with engine.begin() as conexion:
        return conexion.execute(
            text("INSERT INTO usuarios (alias) VALUES (:alias) RETURNING id"), {"alias": alias}
        ).scalar_one()


def insertar_huella(usuario_id: int, **cambios: object) -> int:
    valores = {
        "usuario_id": usuario_id,
        "uuid": str(uuid.uuid4()),
        "titulo": "Paseo de Montejo",
        "contenido": "Un café por la tarde.",
        "latitud": 20.991,
        "longitud": -89.619,
        "animo": "tranquilo",
        "calificacion": 8,
    }
    valores.update(cambios)
    with engine.begin() as conexion:
        return conexion.execute(text(INSERTAR_HUELLA + " RETURNING id"), valores).scalar_one()


def contar(tabla: str) -> int:
    with engine.connect() as conexion:
        return conexion.execute(text(f"SELECT count(*) FROM {tabla}")).scalar_one()


def test_las_tres_tablas_existen() -> None:
    for tabla in ("usuarios", "huellas", "fotos"):
        assert contar(tabla) == 0


def test_alias_unico_sin_distinguir_mayusculas() -> None:
    insertar_usuario("Diego")

    with pytest.raises(IntegrityError, match="usuarios_alias_unico"):
        insertar_usuario("diego")


@pytest.mark.parametrize("alias", ["ab", "con espacio", "ñandú", "a" * 21])
def test_alias_con_formato_invalido_se_rechaza(alias: str) -> None:
    with pytest.raises(Exception, match="usuarios_alias_formato|value too long"):
        insertar_usuario(alias)


@pytest.mark.parametrize(
    ("cambios", "restriccion"),
    [
        ({"titulo": "ab"}, "huellas_titulo_longitud"),
        ({"titulo": "  ab  "}, "huellas_titulo_longitud"),
        ({"contenido": "   "}, "huellas_contenido_no_vacio"),
        ({"calificacion": 0}, "huellas_calificacion_rango"),
        ({"calificacion": 11}, "huellas_calificacion_rango"),
        ({"latitud": 90.5}, "huellas_latitud_rango"),
        ({"latitud": -90.5}, "huellas_latitud_rango"),
        ({"longitud": -180.5}, "huellas_longitud_rango"),
        ({"longitud": 180.5}, "huellas_longitud_rango"),
        ({"latitud": None}, "huellas_ubicacion_completa"),
        ({"animo": "enojado"}, "huellas_animo_valido"),
    ],
)
def test_restricciones_check_de_huellas(cambios: dict, restriccion: str) -> None:
    usuario_id = insertar_usuario("diego")

    with pytest.raises(IntegrityError, match=restriccion):
        insertar_huella(usuario_id, **cambios)


def test_uuid_cliente_es_unico_rn13() -> None:
    usuario_id = insertar_usuario("diego")
    repetido = str(uuid.uuid4())
    insertar_huella(usuario_id, uuid=repetido)

    with pytest.raises(IntegrityError, match="huellas_uuid_cliente_key"):
        insertar_huella(usuario_id, uuid=repetido)


def test_la_base_redondea_coordenadas_a_3_decimales() -> None:
    usuario_id = insertar_usuario("diego")
    huella_id = insertar_huella(usuario_id, latitud=20.96789, longitud=-89.62345)

    with engine.connect() as conexion:
        fila = conexion.execute(
            text("SELECT latitud::text, longitud::text FROM huellas WHERE id = :id"), {"id": huella_id}
        ).one()
    assert tuple(fila) == ("20.968", "-89.623")


def test_borrar_huella_borra_su_foto_en_cascada() -> None:
    usuario_id = insertar_usuario("diego")
    huella_id = insertar_huella(usuario_id)
    with engine.begin() as conexion:
        conexion.execute(
            text("INSERT INTO fotos (huella_id, ruta, ancho, alto, bytes) VALUES (:id, 'x.jpg', 800, 600, 1234)"),
            {"id": huella_id},
        )
        conexion.execute(text("DELETE FROM huellas WHERE id = :id"), {"id": huella_id})

    assert contar("fotos") == 0


def test_borrar_usuario_borra_sus_huellas_en_cascada() -> None:
    usuario_id = insertar_usuario("diego")
    insertar_huella(usuario_id)
    insertar_huella(usuario_id)

    with engine.begin() as conexion:
        conexion.execute(text("DELETE FROM usuarios WHERE id = :id"), {"id": usuario_id})

    assert contar("huellas") == 0


def test_una_sola_foto_por_huella_y_maximo_800_px() -> None:
    usuario_id = insertar_usuario("diego")
    huella_id = insertar_huella(usuario_id)
    insertar_foto = text(
        "INSERT INTO fotos (huella_id, ruta, ancho, alto, bytes) VALUES (:id, 'x.jpg', :ancho, 600, 1234)"
    )
    with engine.begin() as conexion:
        conexion.execute(insertar_foto, {"id": huella_id, "ancho": 800})

    with pytest.raises(IntegrityError, match="fotos_huella_id_key"):
        with engine.begin() as conexion:
            conexion.execute(insertar_foto, {"id": huella_id, "ancho": 800})

    otra_huella = insertar_huella(usuario_id)
    with pytest.raises(IntegrityError, match="fotos_ancho_rango"):
        with engine.begin() as conexion:
            conexion.execute(insertar_foto, {"id": otra_huella, "ancho": 1600})


@pytest.mark.parametrize(
    ("cambios", "restriccion"),
    [
        ({"alto": 0}, "fotos_alto_rango"),
        ({"alto": 1600}, "fotos_alto_rango"),
        ({"bytes": 0}, "fotos_bytes_rango"),
        ({"bytes": 2 * 1024 * 1024 + 1}, "fotos_bytes_rango"),  # RN12: máximo 2 MB
    ],
)
def test_restricciones_check_de_fotos(cambios: dict, restriccion: str) -> None:
    huella_id = insertar_huella(insertar_usuario("diego"))
    valores = {"id": huella_id, "ancho": 800, "alto": 600, "bytes": 1234, **cambios}

    with pytest.raises(IntegrityError, match=restriccion):
        with engine.begin() as conexion:
            conexion.execute(
                text(
                    "INSERT INTO fotos (huella_id, ruta, ancho, alto, bytes)"
                    " VALUES (:id, 'x.jpg', :ancho, :alto, :bytes)"
                ),
                valores,
            )


def test_indices_de_huellas() -> None:
    with engine.connect() as conexion:
        indices = dict(
            conexion.execute(text("SELECT indexname, indexdef FROM pg_indexes WHERE tablename = 'huellas'")).all()
        )
    assert "(fecha DESC, id DESC)" in indices["huellas_fecha_idx"]  # orden de Explorar
    assert "(usuario_id)" in indices["huellas_usuario_idx"]


def test_las_tablas_tienen_comentarios() -> None:
    with engine.connect() as conexion:
        comentarios = conexion.execute(
            text("SELECT obj_description(oid, 'pg_class') FROM pg_class WHERE relname IN ('usuarios', 'huellas', 'fotos')")
        ).scalars().all()
    assert len(comentarios) == 3
    assert all(comentarios)


def test_las_columnas_tienen_comentarios() -> None:
    # Todas menos los id, que se explican solos.
    consulta = text(
        """
        SELECT c.table_name || '.' || c.column_name
        FROM information_schema.columns AS c
        WHERE c.table_schema = 'public'
          AND c.table_name IN ('usuarios', 'huellas', 'fotos')
          AND c.column_name <> 'id'
          AND col_description((c.table_schema || '.' || c.table_name)::regclass, c.ordinal_position) IS NULL
        """
    )
    with engine.connect() as conexion:
        sin_comentario = conexion.execute(consulta).scalars().all()
    assert sin_comentario == []


def describir_columnas_de_modelos(tabla) -> dict[str, tuple[str, bool]]:
    dialecto = postgresql.dialect()
    return {col.name: (col.type.compile(dialect=dialecto), col.nullable) for col in tabla.columns}


def describir_columnas_de_la_base(nombre_tabla: str) -> dict[str, tuple[str, bool]]:
    dialecto = postgresql.dialect()
    return {
        col["name"]: (col["type"].compile(dialect=dialecto), col["nullable"])
        for col in inspect(engine).get_columns(nombre_tabla)
    }


@pytest.mark.parametrize("tabla", Base.metadata.sorted_tables, ids=lambda tabla: tabla.name)
def test_modelos_coinciden_con_la_base(tabla) -> None:
    # Si alguien cambia sql/schema.sql y olvida app/models.py (o al revés), falla aquí.
    assert describir_columnas_de_modelos(tabla) == describir_columnas_de_la_base(tabla.name)
