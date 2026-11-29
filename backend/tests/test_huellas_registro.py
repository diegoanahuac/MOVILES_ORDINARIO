"""POST /huellas: registro, idempotencia (RN13) y reglas RN01, RN02, RN03 y RN05."""

import os
import threading
import time
import uuid
from collections.abc import Iterator
from datetime import datetime, timedelta, timezone

import pytest
from ayudantes import datos_huella
from fastapi.testclient import TestClient
from sqlalchemy import text

from app.database import engine
from app.servicios import huellas as servicio_huellas


def errores_de(respuesta) -> dict[str, str]:
    """{campo: mensaje} de una respuesta 422."""
    assert respuesta.status_code == 422, respuesta.text
    return {error["campo"]: error["mensaje"] for error in respuesta.json()["errores"]}


# ----------------------------------------------------------------------------
# Registro e idempotencia
# ----------------------------------------------------------------------------
def test_registra_huella_con_201(cliente: TestClient, usuario_id: int) -> None:
    datos = datos_huella(usuario_id)

    respuesta = cliente.post("/huellas", json=datos)

    assert respuesta.status_code == 201
    huella = respuesta.json()
    assert huella["id"] == 1
    assert huella["uuid_cliente"] == datos["uuid_cliente"]
    assert huella["usuario_id"] == usuario_id
    assert huella["alias"] == "diego_demo"
    assert huella["titulo"] == datos["titulo"]
    assert huella["contenido"] == datos["contenido"]
    assert huella["fecha"] == datos["fecha"]
    assert huella["latitud"] == 21.285
    assert huella["longitud"] == -89.665
    assert huella["animo"] == "feliz"
    assert huella["calificacion"] == 9
    assert huella["foto_url"] is None
    assert "creado_en" in huella


def test_reenviar_mismo_uuid_no_duplica_rn13(cliente: TestClient, usuario_id: int) -> None:
    datos = datos_huella(usuario_id)
    primera = cliente.post("/huellas", json=datos)

    segunda = cliente.post("/huellas", json=datos)

    assert segunda.status_code == 200
    assert segunda.json() == primera.json()
    assert cliente.get("/huellas").json()["total"] == 1


def test_reenvio_devuelve_la_huella_original_aunque_cambien_los_datos(
    cliente: TestClient, usuario_id: int
) -> None:
    datos = datos_huella(usuario_id, titulo="Primera versión")
    cliente.post("/huellas", json=datos)

    respuesta = cliente.post("/huellas", json={**datos, "titulo": "Otro título"})

    assert respuesta.status_code == 200
    assert respuesta.json()["titulo"] == "Primera versión"


def test_uuid_de_otro_usuario_devuelve_409(cliente: TestClient, crear_usuario) -> None:
    diego = crear_usuario("diego")
    enrique = crear_usuario("enrique")
    datos = datos_huella(diego)
    cliente.post("/huellas", json=datos)

    respuesta = cliente.post("/huellas", json={**datos, "usuario_id": enrique})

    assert respuesta.status_code == 409
    assert respuesta.json() == {
        "detalle": "Ese identificador (UUID) ya pertenece a una huella de otro usuario"
    }


def test_usuario_inexistente_devuelve_404(cliente: TestClient) -> None:
    respuesta = cliente.post("/huellas", json=datos_huella(999))

    assert respuesta.status_code == 404
    assert respuesta.json() == {"detalle": "No existe el usuario 999"}


def test_usuario_id_que_no_cabe_en_integer_devuelve_422(cliente: TestClient) -> None:
    # Antes llegaba a PostgreSQL ("integer out of range") y respondía 503.
    respuesta = cliente.post("/huellas", json=datos_huella(2_147_483_648))

    assert errores_de(respuesta) == {"usuario_id": "debe ser menor o igual a 2147483647"}


@pytest.mark.parametrize("valor", [True, "1"])
def test_usuario_id_debe_ser_entero_de_verdad(cliente: TestClient, usuario_id: int, valor: object) -> None:
    # true valdría 1 en modo laxo y la huella quedaría a nombre del usuario 1.
    respuesta = cliente.post("/huellas", json=datos_huella(valor))

    assert errores_de(respuesta) == {"usuario_id": "debe ser un número entero"}


# ----------------------------------------------------------------------------
# RN13 con peticiones simultáneas
# ----------------------------------------------------------------------------
@pytest.fixture
def carrera_de_uuid(monkeypatch: pytest.MonkeyPatch) -> list:
    """Simula que otra petición guardó el mismo UUID justo después de la consulta.

    La primera búsqueda por UUID dice "no existe" aunque la fila ya está en la
    base; así el INSERT choca con el UNIQUE, como pasa con dos envíos a la vez.
    Devuelve la lista de búsquedas hechas, para comprobar que sí hubo choque.
    """
    buscar_original = servicio_huellas.buscar_por_uuid
    llamadas: list = []

    def buscar_tarde(db, uuid_cliente):
        llamadas.append(uuid_cliente)
        return None if len(llamadas) == 1 else buscar_original(db, uuid_cliente)

    monkeypatch.setattr(servicio_huellas, "buscar_por_uuid", buscar_tarde)
    return llamadas


def test_rn13_reenvio_simultaneo_devuelve_200_y_no_409(
    cliente: TestClient, usuario_id: int, request: pytest.FixtureRequest
) -> None:
    datos = datos_huella(usuario_id)
    primera = cliente.post("/huellas", json=datos).json()
    llamadas = request.getfixturevalue("carrera_de_uuid")  # a partir de aquí hay "carrera"

    respuesta = cliente.post("/huellas", json=datos)

    assert len(llamadas) == 2  # sí pasó por el choque con el UNIQUE
    assert respuesta.status_code == 200
    assert respuesta.json() == primera
    assert cliente.get("/huellas").json()["total"] == 1


def test_rn13_choque_simultaneo_con_uuid_de_otro_usuario_devuelve_409(
    cliente: TestClient, crear_usuario, request: pytest.FixtureRequest
) -> None:
    diego, enrique = crear_usuario("diego"), crear_usuario("enrique")
    datos = datos_huella(diego)
    cliente.post("/huellas", json=datos)
    llamadas = request.getfixturevalue("carrera_de_uuid")

    respuesta = cliente.post("/huellas", json={**datos, "usuario_id": enrique})

    assert len(llamadas) == 2
    assert respuesta.status_code == 409
    assert respuesta.json() == {
        "detalle": "Ese identificador (UUID) ya pertenece a una huella de otro usuario"
    }


def test_rn13_ocho_envios_a_la_vez_crean_una_sola_huella(cliente: TestClient, usuario_id: int) -> None:
    datos = datos_huella(usuario_id)
    barrera = threading.Barrier(8)
    codigos: list[int] = []

    def enviar() -> None:
        barrera.wait()  # todos salen al mismo tiempo
        codigos.append(cliente.post("/huellas", json=datos).status_code)

    hilos = [threading.Thread(target=enviar) for _ in range(8)]
    for hilo in hilos:
        hilo.start()
    for hilo in hilos:
        hilo.join()

    assert sorted(codigos) == [200] * 7 + [201]
    assert cliente.get("/huellas").json()["total"] == 1


def test_uuid_invalido_devuelve_422(cliente: TestClient, usuario_id: int) -> None:
    respuesta = cliente.post("/huellas", json=datos_huella(usuario_id, uuid_cliente="no-es-uuid"))

    assert errores_de(respuesta) == {"uuid_cliente": "debe ser un UUID válido"}


def test_faltan_campos_obligatorios(cliente: TestClient) -> None:
    respuesta = cliente.post("/huellas", json={})

    errores = errores_de(respuesta)
    for campo in ("uuid_cliente", "usuario_id", "titulo", "contenido", "fecha", "animo", "calificacion"):
        assert errores[campo] == "es obligatorio"
    # Latitud y longitud son opcionales.
    assert "latitud" not in errores


def test_detalle_422_resume_los_errores_en_una_frase(cliente: TestClient, usuario_id: int) -> None:
    respuesta = cliente.post("/huellas", json=datos_huella(usuario_id, titulo="ab"))

    assert respuesta.json()["detalle"] == "Datos no válidos: titulo debe tener al menos 3 caracteres"


def test_json_mal_formado_devuelve_422(cliente: TestClient) -> None:
    respuesta = cliente.post(
        "/huellas", content=b'{"titulo": ', headers={"Content-Type": "application/json"}
    )

    assert respuesta.status_code == 422
    assert respuesta.json()["detalle"] == "Datos no válidos: el cuerpo de la petición no es un JSON válido"


# ----------------------------------------------------------------------------
# RN01: título de 3 a 60 caracteres y texto no vacío
# ----------------------------------------------------------------------------
@pytest.mark.parametrize("titulo", ["abc", "a" * 60])
def test_rn01_titulo_en_los_limites_es_valido(cliente: TestClient, usuario_id: int, titulo: str) -> None:
    respuesta = cliente.post("/huellas", json=datos_huella(usuario_id, titulo=titulo))

    assert respuesta.status_code == 201


@pytest.mark.parametrize(
    ("titulo", "mensaje"),
    [
        ("ab", "debe tener al menos 3 caracteres"),
        ("   ab   ", "debe tener al menos 3 caracteres"),  # los espacios no cuentan
        ("", "debe tener al menos 3 caracteres"),
        ("a" * 61, "debe tener como máximo 60 caracteres"),
    ],
)
def test_rn01_titulo_fuera_de_rango(cliente: TestClient, usuario_id: int, titulo: str, mensaje: str) -> None:
    respuesta = cliente.post("/huellas", json=datos_huella(usuario_id, titulo=titulo))

    assert errores_de(respuesta) == {"titulo": mensaje}


def test_rn01_titulo_y_contenido_se_guardan_sin_espacios_extremos(
    cliente: TestClient, usuario_id: int
) -> None:
    datos = datos_huella(usuario_id, titulo="  Hola Mérida  ", contenido="\n Un buen día. \n")

    huella = cliente.post("/huellas", json=datos).json()

    assert huella["titulo"] == "Hola Mérida"
    assert huella["contenido"] == "Un buen día."


@pytest.mark.parametrize("contenido", ["", "    ", "\n\t"])
def test_rn01_contenido_vacio_devuelve_422(cliente: TestClient, usuario_id: int, contenido: str) -> None:
    respuesta = cliente.post("/huellas", json=datos_huella(usuario_id, contenido=contenido))

    assert errores_de(respuesta) == {"contenido": "no puede ir vacío"}


@pytest.mark.parametrize("campo", ["titulo", "contenido"])
def test_texto_con_caracter_nulo_devuelve_422(cliente: TestClient, usuario_id: int, campo: str) -> None:
    # PostgreSQL no guarda el carácter NUL; antes respondía 503.
    respuesta = cliente.post("/huellas", json=datos_huella(usuario_id, **{campo: "Hola\u0000mundo"}))

    assert errores_de(respuesta) == {campo: "no puede contener caracteres nulos"}


# ----------------------------------------------------------------------------
# RN02: calificación entera de 1 a 10
# ----------------------------------------------------------------------------
@pytest.mark.parametrize("calificacion", [1, 10])
def test_rn02_calificacion_en_los_limites(cliente: TestClient, usuario_id: int, calificacion: int) -> None:
    respuesta = cliente.post("/huellas", json=datos_huella(usuario_id, calificacion=calificacion))

    assert respuesta.status_code == 201
    assert respuesta.json()["calificacion"] == calificacion


@pytest.mark.parametrize(
    ("calificacion", "mensaje"),
    [
        (0, "debe ser mayor o igual a 1"),
        (11, "debe ser menor o igual a 10"),
        (-3, "debe ser mayor o igual a 1"),
        (7.5, "debe ser un número entero"),
        ("siete", "debe ser un número entero"),
        # RN02 pide un entero: no se aceptan true (valdría 1), "7" ni 7.0.
        (True, "debe ser un número entero"),
        ("7", "debe ser un número entero"),
        (7.0, "debe ser un número entero"),
    ],
)
def test_rn02_calificacion_invalida(
    cliente: TestClient, usuario_id: int, calificacion: object, mensaje: str
) -> None:
    respuesta = cliente.post("/huellas", json=datos_huella(usuario_id, calificacion=calificacion))

    assert errores_de(respuesta) == {"calificacion": mensaje}


# ----------------------------------------------------------------------------
# RN03: la fecha no puede ser posterior a hoy
# ----------------------------------------------------------------------------
def test_rn03_fecha_futura_devuelve_422(cliente: TestClient, usuario_id: int) -> None:
    pasado_manana = (datetime.now() + timedelta(days=2)).isoformat()

    respuesta = cliente.post("/huellas", json=datos_huella(usuario_id, fecha=pasado_manana))

    assert errores_de(respuesta) == {"fecha": "no puede ser posterior al día de hoy"}


def test_rn03_tolera_unas_horas_por_zona_horaria(cliente: TestClient, usuario_id: int) -> None:
    dentro_de_12_horas = (datetime.now() + timedelta(hours=12)).isoformat()

    respuesta = cliente.post("/huellas", json=datos_huella(usuario_id, fecha=dentro_de_12_horas))

    assert respuesta.status_code == 201


def test_rn03_23_horas_en_el_futuro_es_valida(cliente: TestClient, usuario_id: int) -> None:
    # La tolerancia es de 1 día: 23 h todavía entra.
    fecha = (datetime.now() + timedelta(hours=23)).isoformat()

    respuesta = cliente.post("/huellas", json=datos_huella(usuario_id, fecha=fecha))

    assert respuesta.status_code == 201


def test_rn03_25_horas_en_el_futuro_se_rechaza(cliente: TestClient, usuario_id: int) -> None:
    fecha = (datetime.now() + timedelta(hours=25)).isoformat()

    respuesta = cliente.post("/huellas", json=datos_huella(usuario_id, fecha=fecha))

    assert errores_de(respuesta) == {"fecha": "no puede ser posterior al día de hoy"}


def test_rn03_fecha_futura_con_zona_se_rechaza(cliente: TestClient, usuario_id: int) -> None:
    fecha = (datetime.now(timezone.utc) + timedelta(days=3)).isoformat()

    respuesta = cliente.post("/huellas", json=datos_huella(usuario_id, fecha=fecha))

    assert errores_de(respuesta) == {"fecha": "no puede ser posterior al día de hoy"}


def test_rn03_fecha_como_numero_se_rechaza(cliente: TestClient, usuario_id: int) -> None:
    # 1700000000 serían segundos desde 1970; el contrato pide texto ISO 8601.
    respuesta = cliente.post("/huellas", json=datos_huella(usuario_id, fecha=1700000000))

    assert errores_de(respuesta) == {"fecha": "debe ser una fecha y hora en formato ISO 8601"}


def test_rn03_acepta_fecha_local_sin_zona(cliente: TestClient, usuario_id: int) -> None:
    respuesta = cliente.post("/huellas", json=datos_huella(usuario_id, fecha="2026-11-20T18:30:00"))

    assert respuesta.status_code == 201
    assert respuesta.json()["fecha"] == "2026-11-20T18:30:00"


@pytest.fixture
def zona_merida() -> Iterator[None]:
    """Fija la zona horaria del proceso en Mérida (UTC-6) y la restaura al terminar.

    Así la prueba da lo mismo en esta Mac que en una máquina configurada en UTC.
    """
    anterior = os.environ.get("TZ")
    os.environ["TZ"] = "America/Merida"
    time.tzset()
    yield
    if anterior is None:
        os.environ.pop("TZ", None)
    else:
        os.environ["TZ"] = anterior
    time.tzset()


def test_rn03_acepta_fecha_con_zona_y_la_pasa_a_hora_local(
    cliente: TestClient, usuario_id: int, zona_merida: None
) -> None:
    respuesta = cliente.post("/huellas", json=datos_huella(usuario_id, fecha="2026-11-20T18:30:00+00:00"))

    assert respuesta.status_code == 201
    assert respuesta.json()["fecha"] == "2026-11-20T12:30:00"  # 18:30 UTC = 12:30 en Mérida


def test_rn03_fecha_mal_escrita_devuelve_422(cliente: TestClient, usuario_id: int) -> None:
    respuesta = cliente.post("/huellas", json=datos_huella(usuario_id, fecha="20 de noviembre"))

    assert errores_de(respuesta) == {"fecha": "debe ser una fecha y hora en formato ISO 8601"}


# ----------------------------------------------------------------------------
# RN05: latitud y longitud redondeadas a 3 decimales, y siempre juntas
# ----------------------------------------------------------------------------
def test_rn05_el_servidor_redondea_a_3_decimales(cliente: TestClient, usuario_id: int) -> None:
    datos = datos_huella(usuario_id, latitud=20.967123456, longitud=-89.623789)

    huella = cliente.post("/huellas", json=datos).json()

    assert huella["latitud"] == 20.967
    assert huella["longitud"] == -89.624


def test_rn05_redondeo_tambien_queda_en_la_base(cliente: TestClient, usuario_id: int) -> None:
    cliente.post("/huellas", json=datos_huella(usuario_id, latitud=21.28549, longitud=-89.66551))

    with engine.connect() as conexion:
        latitud, longitud = conexion.execute(text("SELECT latitud, longitud FROM huellas")).one()
    assert str(latitud) == "21.285"
    assert str(longitud) == "-89.666"


def test_huella_sin_ubicacion_es_valida(cliente: TestClient, usuario_id: int) -> None:
    datos = datos_huella(usuario_id, latitud=None, longitud=None)

    huella = cliente.post("/huellas", json=datos).json()

    assert huella["latitud"] is None
    assert huella["longitud"] is None


@pytest.mark.parametrize("cambios", [{"latitud": None}, {"longitud": None}])
def test_latitud_y_longitud_van_juntas(cliente: TestClient, usuario_id: int, cambios: dict) -> None:
    respuesta = cliente.post("/huellas", json=datos_huella(usuario_id, **cambios))

    assert errores_de(respuesta) == {
        "cuerpo": "la latitud y la longitud deben enviarse juntas (las dos o ninguna)"
    }


@pytest.mark.parametrize(
    ("cambios", "campo", "mensaje"),
    [
        ({"latitud": 90.5}, "latitud", "debe ser menor o igual a 90"),
        ({"latitud": -91}, "latitud", "debe ser mayor o igual a -90"),
        ({"longitud": 180.1}, "longitud", "debe ser menor o igual a 180"),
        ({"longitud": -200}, "longitud", "debe ser mayor o igual a -180"),
        ({"latitud": "norte"}, "latitud", "debe ser un número"),
    ],
)
def test_coordenadas_fuera_de_rango(
    cliente: TestClient, usuario_id: int, cambios: dict, campo: str, mensaje: str
) -> None:
    respuesta = cliente.post("/huellas", json=datos_huella(usuario_id, **cambios))

    assert errores_de(respuesta) == {campo: mensaje}


# ----------------------------------------------------------------------------
# Ánimo
# ----------------------------------------------------------------------------
@pytest.mark.parametrize("animo", ["feliz", "tranquilo", "neutral", "cansado", "triste"])
def test_animos_validos(cliente: TestClient, usuario_id: int, animo: str) -> None:
    respuesta = cliente.post("/huellas", json=datos_huella(usuario_id, animo=animo))

    assert respuesta.status_code == 201


@pytest.mark.parametrize("animo", ["enojado", "Feliz", ""])
def test_animo_invalido_devuelve_422(cliente: TestClient, usuario_id: int, animo: str) -> None:
    respuesta = cliente.post("/huellas", json=datos_huella(usuario_id, animo=animo))

    assert errores_de(respuesta) == {
        "animo": "debe ser uno de: feliz, tranquilo, neutral, cansado o triste"
    }


def test_varios_errores_a_la_vez(cliente: TestClient, usuario_id: int) -> None:
    datos = datos_huella(usuario_id, titulo="x", calificacion=50, uuid_cliente=str(uuid.uuid4()))

    errores = errores_de(cliente.post("/huellas", json=datos))

    assert set(errores) == {"titulo", "calificacion"}
