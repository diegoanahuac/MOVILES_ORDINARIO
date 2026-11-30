"""Errores de la API: excepciones de negocio y manejadores que responden JSON con "detalle" en español."""

import logging

from fastapi import FastAPI, Request, status
from fastapi.exceptions import RequestValidationError
from fastapi.responses import JSONResponse
from psycopg.errors import QueryCanceled
from sqlalchemy.exc import DataError, IntegrityError, InterfaceError, OperationalError, SQLAlchemyError
from starlette.exceptions import HTTPException as StarletteHTTPException

registro = logging.getLogger("huellas")


class ErrorDeNegocio(Exception):
    codigo_http = status.HTTP_400_BAD_REQUEST

    def __init__(self, detalle: str) -> None:
        super().__init__(detalle)
        self.detalle = detalle


class NoEncontrado(ErrorDeNegocio):
    codigo_http = status.HTTP_404_NOT_FOUND


class SinPermiso(ErrorDeNegocio):
    codigo_http = status.HTTP_403_FORBIDDEN


class Conflicto(ErrorDeNegocio):
    codigo_http = status.HTTP_409_CONFLICT


class FotoMuyGrande(ErrorDeNegocio):
    codigo_http = status.HTTP_413_CONTENT_TOO_LARGE


class FormatoNoPermitido(ErrorDeNegocio):
    codigo_http = status.HTTP_415_UNSUPPORTED_MEDIA_TYPE


class ServicioNoDisponible(ErrorDeNegocio):
    codigo_http = status.HTTP_503_SERVICE_UNAVAILABLE


class ErrorDeRegla(ValueError):
    pass


MENSAJES_FIJOS = {
    "missing": "es obligatorio",
    "int_parsing": "debe ser un número entero",
    "int_type": "debe ser un número entero",
    "int_from_float": "debe ser un número entero",
    "float_parsing": "debe ser un número",
    "float_type": "debe ser un número",
    "finite_number": "debe ser un número",
    "string_type": "debe ser texto",
    "uuid_parsing": "debe ser un UUID válido",
    "uuid_type": "debe ser un UUID válido",
    "datetime_parsing": "debe ser una fecha y hora en formato ISO 8601",
    "datetime_from_date_parsing": "debe ser una fecha y hora en formato ISO 8601",
    "datetime_type": "debe ser una fecha y hora en formato ISO 8601",
    "json_invalid": "el cuerpo de la petición no es un JSON válido",
    "model_attributes_type": "debe ser un objeto JSON",
    "dict_type": "debe ser un objeto JSON",
}


def traducir_mensaje(error: dict) -> str:
    tipo = error["type"]
    ctx = error.get("ctx", {})
    if tipo in MENSAJES_FIJOS:
        return MENSAJES_FIJOS[tipo]
    if tipo == "value_error":
        return traducir_value_error(ctx.get("error"))
    if tipo == "string_too_short":
        minimo = ctx["min_length"]
        return "no puede ir vacío" if minimo == 1 else f"debe tener al menos {minimo} caracteres"
    if tipo == "string_too_long":
        return f"debe tener como máximo {ctx['max_length']} caracteres"
    if tipo == "greater_than_equal":
        return f"debe ser mayor o igual a {formatear_numero(ctx['ge'])}"
    if tipo == "less_than_equal":
        return f"debe ser menor o igual a {formatear_numero(ctx['le'])}"
    if tipo == "literal_error":
        opciones = str(ctx["expected"]).replace("'", "").replace(" or ", " o ")
        return f"debe ser uno de: {opciones}"
    return "no es válido"


def traducir_value_error(error: object) -> str:
    if isinstance(error, ErrorDeRegla):
        return str(error)
    if "UploadFile" in str(error):
        return "debe ser un archivo de imagen (JPEG o PNG)"
    return "no es válido"


def formatear_numero(valor: float) -> str:
    return str(int(valor)) if float(valor).is_integer() else str(valor)


def nombre_del_campo(error: dict) -> str:
    if error["type"] == "json_invalid":
        return ""
    return ".".join(str(parte) for parte in error["loc"][1:])


def convertir_errores(errores: list[dict]) -> list[dict[str, str]]:
    return [
        {"campo": nombre_del_campo(error) or "cuerpo", "mensaje": traducir_mensaje(error)}
        for error in errores
    ]


def armar_detalle(errores: list[dict[str, str]]) -> str:
    frases = [
        error["mensaje"] if error["campo"] == "cuerpo" else f"{error['campo']} {error['mensaje']}"
        for error in errores
    ]
    return "Datos no válidos: " + "; ".join(frases)


MENSAJES_HTTP = {
    400: "No se pudo leer el cuerpo de la petición (JSON o multipart mal formado)",
    404: "No se encontró la ruta solicitada",
    405: "Método HTTP no permitido en esta ruta",
}


def respuesta_error(codigo: int, detalle: str, **extra: object) -> JSONResponse:
    return JSONResponse(status_code=codigo, content={"detalle": detalle, **extra})


async def manejar_error_de_negocio(request: Request, error: ErrorDeNegocio) -> JSONResponse:
    return respuesta_error(error.codigo_http, error.detalle)


async def manejar_http(request: Request, error: StarletteHTTPException) -> JSONResponse:
    detalle = MENSAJES_HTTP.get(error.status_code, "Error en la petición")
    respuesta = respuesta_error(error.status_code, detalle)
    if error.headers:
        respuesta.headers.update(error.headers)
    return respuesta


async def manejar_validacion(request: Request, error: RequestValidationError) -> JSONResponse:
    errores = convertir_errores(list(error.errors()))
    return respuesta_error(
        status.HTTP_422_UNPROCESSABLE_CONTENT, armar_detalle(errores), errores=errores
    )


async def manejar_integridad(request: Request, error: IntegrityError) -> JSONResponse:
    registro.warning("Conflicto de integridad en la base de datos: %s", error.orig)
    return respuesta_error(status.HTTP_409_CONFLICT, "Los datos chocan con un registro que ya existe")


async def manejar_dato_no_admitido(request: Request, error: DataError) -> JSONResponse:
    registro.warning("Dato no admitido por la base de datos: %s", error.orig)
    return respuesta_error(
        status.HTTP_422_UNPROCESSABLE_CONTENT,
        "Datos no válidos: hay un valor que la base de datos no admite",
        errores=[],
    )


async def manejar_base_de_datos(request: Request, error: SQLAlchemyError) -> JSONResponse:
    registro.error("Error de base de datos en %s %s", request.method, request.url.path, exc_info=error)
    if isinstance(getattr(error, "orig", None), QueryCanceled):
        detalle = "La base de datos tardó demasiado en responder; intenta de nuevo"
    elif isinstance(error, (OperationalError, InterfaceError)):
        detalle = "No se pudo conectar con la base de datos"
    else:
        detalle = "Ocurrió un error en la base de datos"
    return respuesta_error(status.HTTP_503_SERVICE_UNAVAILABLE, detalle)


async def manejar_error_inesperado(request: Request, error: Exception) -> JSONResponse:
    registro.error("Error inesperado en %s %s", request.method, request.url.path, exc_info=error)
    return respuesta_error(status.HTTP_500_INTERNAL_SERVER_ERROR, "Ocurrió un error interno en el servidor")


def registrar_manejadores(app: FastAPI) -> None:
    app.add_exception_handler(ErrorDeNegocio, manejar_error_de_negocio)
    app.add_exception_handler(StarletteHTTPException, manejar_http)
    app.add_exception_handler(RequestValidationError, manejar_validacion)
    app.add_exception_handler(IntegrityError, manejar_integridad)
    app.add_exception_handler(DataError, manejar_dato_no_admitido)
    app.add_exception_handler(SQLAlchemyError, manejar_base_de_datos)
    app.add_exception_handler(Exception, manejar_error_inesperado)
