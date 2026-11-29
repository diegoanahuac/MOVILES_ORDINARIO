"""GET /huellas, GET /huellas/{id} y DELETE /huellas/{id} (RN08)."""

from collections.abc import Callable

import pytest
from ayudantes import datos_huella
from fastapi.testclient import TestClient


# ----------------------------------------------------------------------------
# GET /huellas
# ----------------------------------------------------------------------------
def test_lista_vacia(cliente: TestClient) -> None:
    respuesta = cliente.get("/huellas")

    assert respuesta.status_code == 200
    assert respuesta.json() == {"total": 0, "limite": 20, "desplazamiento": 0, "huellas": []}


def test_ordena_por_fecha_descendente_y_luego_por_id(
    cliente: TestClient, crear_huella: Callable[..., dict]
) -> None:
    vieja = crear_huella(fecha="2026-10-01T09:00:00")
    reciente = crear_huella(fecha="2026-11-20T09:00:00")
    misma_fecha_1 = crear_huella(fecha="2026-11-01T12:00:00")
    misma_fecha_2 = crear_huella(fecha="2026-11-01T12:00:00")

    huellas = cliente.get("/huellas").json()["huellas"]

    # Con la misma fecha, primero la de id mayor (la registrada después).
    assert [h["id"] for h in huellas] == [
        reciente["id"],
        misma_fecha_2["id"],
        misma_fecha_1["id"],
        vieja["id"],
    ]


def test_paginacion_con_limite_y_desplazamiento(
    cliente: TestClient, crear_huella: Callable[..., dict]
) -> None:
    for dia in range(1, 6):  # 5 huellas, del 1 al 5 de noviembre
        crear_huella(titulo=f"Día {dia}", fecha=f"2026-11-0{dia}T10:00:00")

    pagina = cliente.get("/huellas", params={"limite": 2, "desplazamiento": 2}).json()

    assert pagina["total"] == 5
    assert pagina["limite"] == 2
    assert pagina["desplazamiento"] == 2
    assert [h["titulo"] for h in pagina["huellas"]] == ["Día 3", "Día 2"]


def test_desplazamiento_mas_alla_del_final(cliente: TestClient, crear_huella: Callable[..., dict]) -> None:
    crear_huella()

    pagina = cliente.get("/huellas", params={"desplazamiento": 10}).json()

    assert pagina["total"] == 1
    assert pagina["huellas"] == []


@pytest.mark.parametrize(
    ("parametros", "campo", "mensaje"),
    [
        ({"limite": 0}, "limite", "debe ser mayor o igual a 1"),
        ({"limite": 51}, "limite", "debe ser menor o igual a 50"),
        ({"limite": "muchas"}, "limite", "debe ser un número entero"),
        ({"desplazamiento": -1}, "desplazamiento", "debe ser mayor o igual a 0"),
        ({"animo": "enojado"}, "animo", "debe ser uno de: feliz, tranquilo, neutral, cansado o triste"),
    ],
)
def test_parametros_invalidos_devuelven_422(
    cliente: TestClient, parametros: dict, campo: str, mensaje: str
) -> None:
    respuesta = cliente.get("/huellas", params=parametros)

    assert respuesta.status_code == 422
    assert respuesta.json()["errores"] == [{"campo": campo, "mensaje": mensaje}]


def test_limite_maximo_50_es_valido(cliente: TestClient) -> None:
    assert cliente.get("/huellas", params={"limite": 50}).status_code == 200


def test_filtra_por_animo(cliente: TestClient, crear_huella: Callable[..., dict]) -> None:
    crear_huella(animo="feliz")
    triste = crear_huella(animo="triste")

    pagina = cliente.get("/huellas", params={"animo": "triste"}).json()

    assert pagina["total"] == 1
    assert [h["id"] for h in pagina["huellas"]] == [triste["id"]]


def test_animo_vacio_significa_sin_filtro(cliente: TestClient, crear_huella: Callable[..., dict]) -> None:
    crear_huella(animo="feliz")
    crear_huella(animo="triste")

    respuesta = cliente.get("/huellas?limite=20&desplazamiento=0&animo=")

    assert respuesta.status_code == 200
    assert respuesta.json()["total"] == 2


def test_filtra_por_autor(
    cliente: TestClient, crear_usuario: Callable[[str], int], crear_huella: Callable[..., dict]
) -> None:
    enrique = crear_usuario("enrique")
    crear_huella()  # de diego_demo
    de_enrique = crear_huella(usuario_id=enrique)

    pagina = cliente.get("/huellas", params={"usuario_id": enrique}).json()

    assert pagina["total"] == 1
    assert pagina["huellas"][0]["id"] == de_enrique["id"]
    assert pagina["huellas"][0]["alias"] == "enrique"


# ----------------------------------------------------------------------------
# GET /huellas/{id}
# ----------------------------------------------------------------------------
def test_detalle_de_una_huella(cliente: TestClient, crear_huella: Callable[..., dict]) -> None:
    creada = crear_huella()

    respuesta = cliente.get(f"/huellas/{creada['id']}")

    assert respuesta.status_code == 200
    assert respuesta.json() == creada


def test_detalle_de_huella_inexistente_devuelve_404(cliente: TestClient) -> None:
    respuesta = cliente.get("/huellas/999")

    assert respuesta.status_code == 404
    assert respuesta.json() == {"detalle": "No existe la huella 999"}


def test_id_que_no_es_numero_devuelve_422(cliente: TestClient) -> None:
    respuesta = cliente.get("/huellas/abc")

    assert respuesta.status_code == 422
    assert respuesta.json()["errores"] == [{"campo": "huella_id", "mensaje": "debe ser un número entero"}]


def test_id_maximo_de_integer_responde_404(cliente: TestClient) -> None:
    respuesta = cliente.get("/huellas/2147483647")

    assert respuesta.status_code == 404
    assert respuesta.json() == {"detalle": "No existe la huella 2147483647"}


# Números que no caben en INTEGER/BIGINT de PostgreSQL. Antes llegaban a la base
# y respondían 503 ("error en la base de datos"); ahora son 422 en español.
@pytest.mark.parametrize(
    ("metodo", "ruta", "campo"),
    [
        ("get", "/huellas/2147483648", "huella_id"),
        ("get", "/huellas/999999999999999999999999", "huella_id"),
        ("delete", "/huellas/99999999999?usuario_id=1", "huella_id"),
        ("delete", "/huellas/1?usuario_id=99999999999", "usuario_id"),
        ("get", "/huellas?usuario_id=99999999999", "usuario_id"),
        ("get", "/huellas?desplazamiento=99999999999999999999", "desplazamiento"),
        ("post", "/huellas/99999999999/foto", "huella_id"),
    ],
)
def test_numeros_que_no_caben_en_la_base_devuelven_422(
    cliente: TestClient, metodo: str, ruta: str, campo: str
) -> None:
    respuesta = cliente.request(metodo, ruta, files={"archivo": ("f.jpg", b"x")} if metodo == "post" else None)

    assert respuesta.status_code == 422
    assert respuesta.json()["errores"] == [
        {"campo": campo, "mensaje": "debe ser menor o igual a 2147483647"}
    ]


# ----------------------------------------------------------------------------
# DELETE /huellas/{id}?usuario_id=  (RN08)
# ----------------------------------------------------------------------------
def test_el_autor_borra_su_huella(cliente: TestClient, usuario_id: int, crear_huella: Callable[..., dict]) -> None:
    huella = crear_huella()

    respuesta = cliente.delete(f"/huellas/{huella['id']}", params={"usuario_id": usuario_id})

    assert respuesta.status_code == 204
    assert respuesta.content == b""
    assert cliente.get(f"/huellas/{huella['id']}").status_code == 404


def test_rn08_otro_usuario_no_puede_borrar(
    cliente: TestClient, crear_usuario: Callable[[str], int], crear_huella: Callable[..., dict]
) -> None:
    huella = crear_huella()
    intruso = crear_usuario("intruso")

    respuesta = cliente.delete(f"/huellas/{huella['id']}", params={"usuario_id": intruso})

    assert respuesta.status_code == 403
    assert respuesta.json() == {"detalle": "Sólo el autor puede borrar esta huella"}
    assert cliente.get(f"/huellas/{huella['id']}").status_code == 200  # sigue ahí


def test_borrar_huella_inexistente_devuelve_404(cliente: TestClient, usuario_id: int) -> None:
    respuesta = cliente.delete("/huellas/999", params={"usuario_id": usuario_id})

    assert respuesta.status_code == 404
    assert respuesta.json() == {"detalle": "No existe la huella 999"}


def test_borrar_sin_usuario_id_devuelve_422(cliente: TestClient, crear_huella: Callable[..., dict]) -> None:
    huella = crear_huella()

    respuesta = cliente.delete(f"/huellas/{huella['id']}")

    assert respuesta.status_code == 422
    assert respuesta.json()["errores"] == [{"campo": "usuario_id", "mensaje": "es obligatorio"}]


def test_reenviar_despues_de_borrar_crea_de_nuevo(cliente: TestClient, usuario_id: int) -> None:
    datos = datos_huella(usuario_id)
    primera = cliente.post("/huellas", json=datos).json()
    cliente.delete(f"/huellas/{primera['id']}", params={"usuario_id": usuario_id})

    respuesta = cliente.post("/huellas", json=datos)

    assert respuesta.status_code == 201
    assert respuesta.json()["id"] != primera["id"]


# ----------------------------------------------------------------------------
# Errores generales
# ----------------------------------------------------------------------------
def test_ruta_inexistente_responde_json_en_espanol(cliente: TestClient) -> None:
    respuesta = cliente.get("/no-existe")

    assert respuesta.status_code == 404
    assert respuesta.json() == {"detalle": "No se encontró la ruta solicitada"}


def test_metodo_no_permitido_responde_json_en_espanol(cliente: TestClient) -> None:
    respuesta = cliente.put("/salud")

    assert respuesta.status_code == 405
    assert respuesta.json() == {"detalle": "Método HTTP no permitido en esta ruta"}
    assert "GET" in respuesta.headers["allow"]
