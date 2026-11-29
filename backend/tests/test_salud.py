"""GET /salud y respuesta cuando la base de datos no responde."""

from collections.abc import Iterator

import pytest
from fastapi.testclient import TestClient
from sqlalchemy import create_engine, text
from sqlalchemy.orm import Session, sessionmaker

from app.config import configuracion
from app.database import engine, get_db
from app.main import app


def test_salud_responde_ok(cliente: TestClient) -> None:
    respuesta = cliente.get("/salud")

    assert respuesta.status_code == 200
    assert respuesta.json() == {"estado": "ok", "base_de_datos": "ok", "version": "1.0"}


def usar_base(url: str, **connect_args: object) -> Iterator[None]:
    """Hace que la API use otra conexión durante una prueba."""
    otro_engine = create_engine(url, connect_args=connect_args)
    OtraSesion = sessionmaker(bind=otro_engine)

    def get_db_de_prueba() -> Iterator[Session]:
        with OtraSesion() as sesion:
            yield sesion

    app.dependency_overrides[get_db] = get_db_de_prueba
    yield
    app.dependency_overrides.clear()
    otro_engine.dispose()


@pytest.fixture
def base_caida(cliente: TestClient) -> Iterator[None]:
    """Simula PostgreSQL apagado: sesiones hacia un puerto donde no hay nadie."""
    yield from usar_base("postgresql+psycopg://postgres@/huellas_test?host=/tmp&port=1", connect_timeout=1)


@pytest.fixture
def base_sin_tablas(cliente: TestClient) -> Iterator[None]:
    """Simula una base a la que no se le aplicó sql/schema.sql.

    Se conecta a huellas_test buscando las tablas en un esquema que no existe,
    así que PostgreSQL no encuentra usuarios, huellas ni fotos.
    """
    yield from usar_base(configuracion.DATABASE_URL, options="-c search_path=esquema_vacio")


def test_salud_sin_base_de_datos_devuelve_503(cliente: TestClient, base_caida: None) -> None:
    respuesta = cliente.get("/salud")

    assert respuesta.status_code == 503
    assert respuesta.json() == {"detalle": "No se pudo conectar con la base de datos"}


def test_error_de_base_de_datos_no_filtra_trazas(cliente: TestClient, base_caida: None) -> None:
    respuesta = cliente.post("/usuarios", json={"alias": "diego"})

    assert respuesta.status_code == 503
    assert respuesta.json() == {"detalle": "No se pudo conectar con la base de datos"}
    # Nada de detalles internos (rutas, nombres de librerías, puertos).
    assert "Traceback" not in respuesta.text
    assert "psycopg" not in respuesta.text
    assert "5433" not in respuesta.text


def test_salud_sin_tablas_devuelve_503_y_dice_que_hacer(cliente: TestClient, base_sin_tablas: None) -> None:
    respuesta = cliente.get("/salud")

    assert respuesta.status_code == 503
    assert respuesta.json() == {"detalle": "La base de datos no tiene las tablas: ejecuta sql/schema.sql"}


def test_las_consultas_se_cortan_a_los_5_segundos() -> None:
    # RNF04: si otra sesión (psql, pgAdmin) deja una tabla bloqueada, la consulta
    # se cancela a los 5 s y la app recibe un 503 antes de sus 10 s de espera.
    with engine.connect() as conexion:
        assert conexion.execute(text("SHOW statement_timeout")).scalar_one() == "5s"
