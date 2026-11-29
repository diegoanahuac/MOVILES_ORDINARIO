"""POST /usuarios (RN09)."""

import threading

import pytest
from fastapi.testclient import TestClient

from app.servicios import usuarios as servicio_usuarios


def test_registra_alias_nuevo_con_201(cliente: TestClient) -> None:
    respuesta = cliente.post("/usuarios", json={"alias": "diego_demo"})

    assert respuesta.status_code == 201
    datos = respuesta.json()
    assert datos["id"] == 1
    assert datos["alias"] == "diego_demo"
    assert "creado_en" in datos


def test_alias_existente_devuelve_el_mismo_registro_con_200(cliente: TestClient) -> None:
    primero = cliente.post("/usuarios", json={"alias": "enrique"}).json()

    respuesta = cliente.post("/usuarios", json={"alias": "enrique"})

    assert respuesta.status_code == 200
    assert respuesta.json() == primero


def test_alias_no_distingue_mayusculas(cliente: TestClient) -> None:
    primero = cliente.post("/usuarios", json={"alias": "Rodrigo"}).json()

    respuesta = cliente.post("/usuarios", json={"alias": "RODRIGO"})

    assert respuesta.status_code == 200
    # Se devuelve el registro original, con el alias como se escribió la primera vez.
    assert respuesta.json() == primero
    assert respuesta.json()["alias"] == "Rodrigo"


def test_alias_se_recorta_espacios(cliente: TestClient) -> None:
    respuesta = cliente.post("/usuarios", json={"alias": "  diego  "})

    assert respuesta.status_code == 201
    assert respuesta.json()["alias"] == "diego"


@pytest.mark.parametrize("alias", ["abc", "a" * 20, "Diego_2026", "___"])
def test_alias_en_los_limites_es_valido(cliente: TestClient, alias: str) -> None:
    assert cliente.post("/usuarios", json={"alias": alias}).status_code == 201


@pytest.mark.parametrize(
    "alias",
    ["ab", "a" * 21, "con espacio", "ñandú", "guion-medio", "punto.final", "", "   "],
)
def test_alias_invalido_devuelve_422_en_espanol(cliente: TestClient, alias: str) -> None:
    respuesta = cliente.post("/usuarios", json={"alias": alias})

    assert respuesta.status_code == 422
    datos = respuesta.json()
    assert datos["detalle"] == "Datos no válidos: alias debe tener de 3 a 20 letras, números o guion bajo"
    assert datos["errores"] == [
        {"campo": "alias", "mensaje": "debe tener de 3 a 20 letras, números o guion bajo"}
    ]


def test_sin_alias_devuelve_422(cliente: TestClient) -> None:
    respuesta = cliente.post("/usuarios", json={})

    assert respuesta.status_code == 422
    assert respuesta.json()["errores"] == [{"campo": "alias", "mensaje": "es obligatorio"}]


def test_alias_que_no_es_texto_devuelve_422(cliente: TestClient) -> None:
    respuesta = cliente.post("/usuarios", json={"alias": 12345})

    assert respuesta.status_code == 422
    assert respuesta.json()["errores"][0] == {"campo": "alias", "mensaje": "debe ser texto"}


# ----------------------------------------------------------------------------
# RN09 con peticiones simultáneas
# ----------------------------------------------------------------------------
def test_registro_simultaneo_del_mismo_alias_devuelve_200(
    cliente: TestClient, monkeypatch: pytest.MonkeyPatch
) -> None:
    primero = cliente.post("/usuarios", json={"alias": "enrique"}).json()
    # Simula que la otra petición guardó el alias justo después de la consulta:
    # la primera búsqueda dice "no existe" y el INSERT choca con el índice único.
    buscar_original = servicio_usuarios.buscar_por_alias
    llamadas: list[str] = []

    def buscar_tarde(db, alias):
        llamadas.append(alias)
        return None if len(llamadas) == 1 else buscar_original(db, alias)

    monkeypatch.setattr(servicio_usuarios, "buscar_por_alias", buscar_tarde)

    respuesta = cliente.post("/usuarios", json={"alias": "ENRIQUE"})

    assert len(llamadas) == 2  # sí pasó por el choque con el índice único
    assert respuesta.status_code == 200
    assert respuesta.json() == primero


def test_ocho_registros_a_la_vez_del_mismo_alias(cliente: TestClient) -> None:
    barrera = threading.Barrier(8)
    respuestas: list = []

    def registrar() -> None:
        barrera.wait()  # todos salen al mismo tiempo
        respuestas.append(cliente.post("/usuarios", json={"alias": "carrera"}))

    hilos = [threading.Thread(target=registrar) for _ in range(8)]
    for hilo in hilos:
        hilo.start()
    for hilo in hilos:
        hilo.join()

    assert sorted(r.status_code for r in respuestas) == [200] * 7 + [201]
    assert len({r.json()["id"] for r in respuestas}) == 1
