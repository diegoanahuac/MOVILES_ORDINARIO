"""Manejadores de error de app/errores.py: siempre JSON con "detalle" en español."""

from collections.abc import Callable, Iterator

import pytest
from fastapi.testclient import TestClient
from psycopg.errors import QueryCanceled
from sqlalchemy.exc import DataError, IntegrityError, OperationalError, ProgrammingError, SQLAlchemyError

from app.database import get_db
from app.main import app


# ----------------------------------------------------------------------------
# Errores que genera FastAPI/Starlette por su cuenta (en inglés) -> español
# ----------------------------------------------------------------------------
def test_multipart_sin_boundary_responde_400_en_espanol(cliente: TestClient) -> None:
    respuesta = cliente.post(
        "/huellas/1/foto", content=b"basura", headers={"Content-Type": "multipart/form-data"}
    )

    assert respuesta.status_code == 400
    assert respuesta.json() == {
        "detalle": "No se pudo leer el cuerpo de la petición (JSON o multipart mal formado)"
    }


def test_multipart_mal_formado_responde_400_en_espanol(cliente: TestClient) -> None:
    respuesta = cliente.post(
        "/huellas/1/foto",
        content=b"basura",
        headers={"Content-Type": "multipart/form-data; boundary=XYZ"},
    )

    assert respuesta.status_code == 400
    assert respuesta.json()["detalle"].startswith("No se pudo leer el cuerpo")


def test_json_con_bytes_invalidos_responde_400_en_espanol(cliente: TestClient) -> None:
    respuesta = cliente.post(
        "/usuarios", content=b'{"alias":"\xff\xfe"}', headers={"Content-Type": "application/json"}
    )

    assert respuesta.status_code == 400
    assert respuesta.json()["detalle"].startswith("No se pudo leer el cuerpo")


def test_archivo_enviado_como_texto_responde_422_en_espanol(cliente: TestClient) -> None:
    respuesta = cliente.post("/huellas/1/foto", data={"archivo": "hola"})

    assert respuesta.status_code == 422
    assert respuesta.json() == {
        "detalle": "Datos no válidos: archivo debe ser un archivo de imagen (JPEG o PNG)",
        "errores": [{"campo": "archivo", "mensaje": "debe ser un archivo de imagen (JPEG o PNG)"}],
    }


# ----------------------------------------------------------------------------
# Errores de la base de datos (simulados con una sesión que falla)
# ----------------------------------------------------------------------------
class SesionQueFalla:
    """Sesión falsa: cualquier consulta lanza el error indicado."""

    def __init__(self, error: Exception) -> None:
        self.error = error

    def scalar(self, *args: object, **kwargs: object) -> None:
        raise self.error

    execute = scalar


@pytest.fixture
def base_que_falla(cliente: TestClient) -> Iterator[Callable[[Exception], None]]:
    def usar(error: Exception) -> None:
        app.dependency_overrides[get_db] = lambda: SesionQueFalla(error)

    yield usar
    app.dependency_overrides.clear()


def error_de_base(clase: type, mensaje: str) -> Exception:
    return clase("SELECT ...", {}, Exception(mensaje))


def test_dato_que_la_base_no_admite_responde_422(
    cliente: TestClient, base_que_falla: Callable[[Exception], None]
) -> None:
    base_que_falla(error_de_base(DataError, "integer out of range"))

    respuesta = cliente.get("/salud")

    assert respuesta.status_code == 422
    assert respuesta.json() == {
        "detalle": "Datos no válidos: hay un valor que la base de datos no admite",
        "errores": [],
    }


def test_choque_de_integridad_responde_409(
    cliente: TestClient, base_que_falla: Callable[[Exception], None]
) -> None:
    base_que_falla(error_de_base(IntegrityError, "duplicate key"))

    respuesta = cliente.get("/salud")

    assert respuesta.status_code == 409
    assert respuesta.json() == {"detalle": "Los datos chocan con un registro que ya existe"}


def test_otro_error_de_base_responde_503_sin_trazas(
    cliente: TestClient, base_que_falla: Callable[[Exception], None]
) -> None:
    base_que_falla(error_de_base(ProgrammingError, "relation huellas does not exist"))

    respuesta = cliente.get("/salud")

    assert respuesta.status_code == 503
    assert respuesta.json() == {"detalle": "Ocurrió un error en la base de datos"}


def test_error_de_sqlalchemy_sin_causa_de_postgresql_responde_503(
    cliente: TestClient, base_que_falla: Callable[[Exception], None]
) -> None:
    # Algunos errores de SQLAlchemy no vienen de PostgreSQL (no traen .orig).
    base_que_falla(SQLAlchemyError("la sesión está en un estado inválido"))

    respuesta = cliente.get("/salud")

    assert respuesta.status_code == 503
    assert respuesta.json() == {"detalle": "Ocurrió un error en la base de datos"}


def test_consulta_que_tarda_demasiado_responde_503(
    cliente: TestClient, base_que_falla: Callable[[Exception], None]
) -> None:
    # Lo que pasa cuando otra sesión deja una tabla bloqueada más de 5 s.
    base_que_falla(OperationalError("SELECT ...", {}, QueryCanceled("canceling statement due to statement timeout")))

    respuesta = cliente.get("/salud")

    assert respuesta.status_code == 503
    assert respuesta.json() == {"detalle": "La base de datos tardó demasiado en responder; intenta de nuevo"}


def test_error_inesperado_responde_500_en_espanol(
    carpeta_fotos: object, base_que_falla: Callable[[Exception], None]
) -> None:
    base_que_falla(RuntimeError("error de programación"))

    with TestClient(app, raise_server_exceptions=False) as cliente:
        respuesta = cliente.get("/salud")

    assert respuesta.status_code == 500
    assert respuesta.json() == {"detalle": "Ocurrió un error interno en el servidor"}
