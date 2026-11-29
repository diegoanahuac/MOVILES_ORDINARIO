"""RNF06: la API está documentada con OpenAPI (Swagger en /docs), en español."""

from fastapi.testclient import TestClient

RUTAS_DEL_CONTRATO = {
    ("get", "/salud"),
    ("post", "/usuarios"),
    ("post", "/huellas"),
    ("get", "/huellas"),
    ("get", "/huellas/{huella_id}"),
    ("delete", "/huellas/{huella_id}"),
    ("post", "/huellas/{huella_id}/foto"),
    ("get", "/fotos/{archivo}"),
}


def test_swagger_disponible_en_docs(cliente: TestClient) -> None:
    respuesta = cliente.get("/docs")

    assert respuesta.status_code == 200
    assert "swagger" in respuesta.text.lower()


def test_la_raiz_lleva_a_la_documentacion(cliente: TestClient) -> None:
    respuesta = cliente.get("/", follow_redirects=False)

    assert respuesta.status_code == 307
    assert respuesta.headers["location"] == "/docs"


def test_openapi_tiene_todas_las_rutas_del_contrato(cliente: TestClient) -> None:
    esquema = cliente.get("/openapi.json").json()

    assert esquema["info"]["title"] == "Huellas API"
    assert esquema["info"]["version"] == "1.0"
    rutas = {(metodo, ruta) for ruta, metodos in esquema["paths"].items() for metodo in metodos}
    assert rutas == RUTAS_DEL_CONTRATO


def test_cada_endpoint_tiene_resumen_y_descripcion(cliente: TestClient) -> None:
    esquema = cliente.get("/openapi.json").json()

    for ruta, metodos in esquema["paths"].items():
        for metodo, operacion in metodos.items():
            assert operacion.get("summary"), f"{metodo.upper()} {ruta} sin resumen"
            assert operacion.get("description"), f"{metodo.upper()} {ruta} sin descripción"


def test_los_errores_documentados_usan_detalle(cliente: TestClient) -> None:
    esquema = cliente.get("/openapi.json").json()

    respuestas_422 = esquema["paths"]["/huellas"]["post"]["responses"]["422"]
    assert respuestas_422["content"]["application/json"]["schema"]["$ref"].endswith("/ErrorValidacion")
    assert "detalle" in esquema["components"]["schemas"]["ErrorRespuesta"]["properties"]


def test_no_quedan_textos_en_ingles_en_las_respuestas(cliente: TestClient) -> None:
    esquema = cliente.get("/openapi.json").json()

    for ruta, metodos in esquema["paths"].items():
        for metodo, operacion in metodos.items():
            for codigo, respuesta in operacion["responses"].items():
                descripcion = respuesta["description"]
                assert descripcion not in ("Successful Response", "Validation Error"), (
                    f"{metodo.upper()} {ruta} {codigo}: {descripcion}"
                )
    # El 422 por omisión de FastAPI ({"detail": [...]}) no es la forma real de
    # nuestros errores ({"detalle", "errores"}); no debe aparecer en Swagger.
    assert "HTTPValidationError" not in esquema["components"]["schemas"]
