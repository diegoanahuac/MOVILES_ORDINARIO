"""Preparación común de las pruebas.

- Usan la base huellas_test, nunca huellas_db.
- Antes de todas las pruebas se ejecuta sql/schema.sql completo: así también se
  prueba el script de base de datos que se entrega (RNF08).
- Entre prueba y prueba se vacían las tablas, para que ninguna dependa de otra.
- Las fotos se guardan en una carpeta temporal que pytest borra solo.
"""

import os
from collections.abc import Callable, Iterator
from pathlib import Path

import pytest
from sqlalchemy.engine import make_url

URL_PRUEBAS = os.environ.get(
    "HUELLAS_TEST_DATABASE_URL",
    "postgresql+psycopg://postgres@/huellas_test?host=/tmp&port=5433",
)

# Protección: schema.sql borra las tablas, así que nunca debe correr sobre la
# base de desarrollo o de la demo por un error de configuración.
if not (make_url(URL_PRUEBAS).database or "").endswith("_test"):
    pytest.exit(f"La base de pruebas debe terminar en _test: {URL_PRUEBAS}", returncode=2)

# Debe definirse ANTES de importar la app, porque el engine se crea al importar
# app.database. Una variable de entorno tiene prioridad sobre el archivo .env.
os.environ["DATABASE_URL"] = URL_PRUEBAS

from fastapi.testclient import TestClient  # noqa: E402
from sqlalchemy import text  # noqa: E402

from app.config import configuracion  # noqa: E402
from app.database import engine  # noqa: E402
from app.main import app  # noqa: E402
from ayudantes import datos_huella  # noqa: E402

ESQUEMA = Path(__file__).resolve().parent.parent / "sql" / "schema.sql"

# Número cualquiera que identifica el candado de las pruebas en PostgreSQL.
CANDADO_PRUEBAS = 424242


@pytest.fixture(scope="session", autouse=True)
def base_de_pruebas() -> Iterator[None]:
    """Crea las tablas de huellas_test ejecutando sql/schema.sql tal cual.

    Si alguien corre pytest dos veces a la vez sobre la misma base, cada corrida
    borraría los datos de la otra. Un candado de PostgreSQL (advisory lock) hace
    que la segunda corrida espere a que termine la primera.
    """
    candado = engine.raw_connection()
    cursor = candado.cursor()
    cursor.execute("SET statement_timeout = 0")  # esperar el candado sin límite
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
    """Cada prueba empieza con las tablas vacías y los ids desde 1."""
    with engine.begin() as conexion:
        conexion.execute(text("TRUNCATE fotos, huellas, usuarios RESTART IDENTITY CASCADE"))


@pytest.fixture
def carpeta_fotos(tmp_path: Path, monkeypatch: pytest.MonkeyPatch) -> Path:
    carpeta = tmp_path / "uploads"
    monkeypatch.setattr(configuracion, "CARPETA_FOTOS", carpeta)
    return carpeta


@pytest.fixture
def cliente(carpeta_fotos: Path) -> Iterator[TestClient]:
    # El "with" ejecuta el arranque de la app (crea la carpeta de fotos).
    with TestClient(app) as cliente:
        yield cliente


# ----------------------------------------------------------------------------
# Ayudantes para crear datos
# ----------------------------------------------------------------------------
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
