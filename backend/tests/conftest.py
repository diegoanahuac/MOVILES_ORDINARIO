"""Preparación de las pruebas: usa huellas_test, aplica sql/schema.sql y vacía las tablas entre pruebas."""

import os
from collections.abc import Callable, Iterator
from pathlib import Path

import pytest
from sqlalchemy.engine import make_url

URL_PRUEBAS = os.environ.get(
    "HUELLAS_TEST_DATABASE_URL",
    "postgresql+psycopg://postgres@/huellas_test?host=/tmp&port=5433",
)

if not (make_url(URL_PRUEBAS).database or "").endswith("_test"):
    pytest.exit(f"La base de pruebas debe terminar en _test: {URL_PRUEBAS}", returncode=2)

os.environ["DATABASE_URL"] = URL_PRUEBAS

from fastapi.testclient import TestClient  # noqa: E402
from sqlalchemy import text  # noqa: E402

from app.config import configuracion  # noqa: E402
from app.database import engine  # noqa: E402
from app.main import app  # noqa: E402
from ayudantes import datos_huella  # noqa: E402

ESQUEMA = Path(__file__).resolve().parent.parent / "sql" / "schema.sql"

CANDADO_PRUEBAS = 424242


@pytest.fixture(scope="session", autouse=True)
def base_de_pruebas() -> Iterator[None]:
    candado = engine.raw_connection()
    cursor = candado.cursor()
    cursor.execute("SET statement_timeout = 0")
    cursor.execute("SELECT pg_advisory_lock(%s)", (CANDADO_PRUEBAS,))
    candado.commit()
    try:
        conexion = engine.raw_connection()
        try:
            conexion.cursor().execute(ESQUEMA.read_text(encoding="utf-8"))
            conexion.commit()
        finally:
            conexion.close()
        yield
    finally:
        cursor.execute("SELECT pg_advisory_unlock(%s)", (CANDADO_PRUEBAS,))
        candado.commit()
        candado.close()
        engine.dispose()


@pytest.fixture(autouse=True)
def tablas_vacias() -> None:
    with engine.begin() as conexion:
        conexion.execute(text("TRUNCATE fotos, huellas, usuarios RESTART IDENTITY CASCADE"))


@pytest.fixture
def carpeta_fotos(tmp_path: Path, monkeypatch: pytest.MonkeyPatch) -> Path:
    carpeta = tmp_path / "uploads"
    monkeypatch.setattr(configuracion, "CARPETA_FOTOS", carpeta)
    return carpeta


@pytest.fixture
def cliente(carpeta_fotos: Path) -> Iterator[TestClient]:
    with TestClient(app) as cliente:
        yield cliente


@pytest.fixture
def crear_usuario(cliente: TestClient) -> Callable[[str], int]:
    def crear(alias: str = "diego_demo") -> int:
        respuesta = cliente.post("/usuarios", json={"alias": alias})
        assert respuesta.status_code in (200, 201), respuesta.text
        return respuesta.json()["id"]

    return crear


@pytest.fixture
def usuario_id(crear_usuario: Callable[[str], int]) -> int:
    return crear_usuario("diego_demo")


@pytest.fixture
def crear_huella(cliente: TestClient, usuario_id: int) -> Callable[..., dict]:
    def crear(**cambios: object) -> dict:
        cambios.setdefault("usuario_id", usuario_id)
        respuesta = cliente.post("/huellas", json=datos_huella(**cambios))
        assert respuesta.status_code == 201, respuesta.text
        return respuesta.json()

    return crear
