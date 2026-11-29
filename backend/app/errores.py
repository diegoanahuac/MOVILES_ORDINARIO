"""Errores de la API.

Regla del contrato: TODAS las respuestas de error son JSON con un campo
"detalle" en español, que la app muestra tal cual al usuario (RNF05):

    {"detalle": "No existe la huella 7"}

Este módulo tiene dos partes:
1. Excepciones de negocio que lanzan los servicios (NoEncontrado, SinPermiso...).
   Los servicios no saben nada de HTTP; cada excepción trae su código.
2. Manejadores que convierten cualquier error (de negocio, de validación, de
   FastAPI o de la base de datos) en ese JSON, sin mostrar trazas internas.
"""

import logging

from fastapi import FastAPI, Request, status
from fastapi.exceptions import RequestValidationError
from fastapi.responses import JSONResponse
from psycopg.errors import QueryCanceled
from sqlalchemy.exc import DataError, IntegrityError, InterfaceError, OperationalError, SQLAlchemyError
from starlette.exceptions import HTTPException as StarletteHTTPException

registro = logging.getLogger("huellas")


# ----------------------------------------------------------------------------
# 1. Excepciones de negocio
# ----------------------------------------------------------------------------
class ErrorDeNegocio(Exception):
    """Error esperado: algo que el cliente pidió y no se puede hacer."""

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
    """Lo lanzan los validadores de schemas.py con un mensaje ya escrito en español.

    Es un ValueError para que Pydantic lo convierta en un error 422. Tener una
    clase propia permite distinguir nuestros mensajes de los ValueError en
    inglés que lanzan FastAPI o Pydantic (ver traducir_mensaje).
    """


# ----------------------------------------------------------------------------
# 2. Traducción de los errores de validación de Pydantic al español
# ----------------------------------------------------------------------------
# Cada mensaje se lee después del nombre del campo: "titulo debe tener al menos 3 caracteres".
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
    """Devuelve el mensaje en español para un error de Pydantic."""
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
    # Errores de nuestros validadores (schemas.py): el texto ya está en español.
    if isinstance(error, ErrorDeRegla):
        return str(error)
    # FastAPI lanza este ValueError (en inglés) cuando "archivo" llega como
    # texto y no como archivo en el multipart.
    if "UploadFile" in str(error):
        return "debe ser un archivo de imagen (JPEG o PNG)"
    return "no es válido"


def formatear_numero(valor: float) -> str:
    """-90.0 -> "-90"; 2147483647 -> "2147483647"; 0.5 -> "0.5"."""
    return str(int(valor)) if float(valor).is_integer() else str(valor)


def nombre_del_campo(error: dict) -> str:
    """("body", "titulo") -> "titulo"; ("query", "limite") -> "limite"; ("body",) -> ""."""
    if error["type"] == "json_invalid":
        return ""  # La ubicación es una posición en el texto, no un campo.
    return ".".join(str(parte) for parte in error["loc"][1:])


def convertir_errores(errores: list[dict]) -> list[dict[str, str]]:
    return [
        {"campo": nombre_del_campo(error) or "cuerpo", "mensaje": traducir_mensaje(error)}
        for error in errores
    ]


def armar_detalle(errores: list[dict[str, str]]) -> str:
    """Une los errores en una sola frase para mostrarla en la app."""
    frases = [
        error["mensaje"] if error["campo"] == "cuerpo" else f"{error['campo']} {error['mensaje']}"
        for error in errores
    ]
    return "Datos no válidos: " + "; ".join(frases)


# ----------------------------------------------------------------------------
# 3. Manejadores
# ----------------------------------------------------------------------------
# Mensajes en español para los errores que genera FastAPI/Starlette por su cuenta.
# Nuestro código nunca lanza HTTPException (usa ErrorDeNegocio), así que todos
# estos textos vienen en inglés ("Not Found", "Missing boundary in multipart."...)
# y se reemplazan según el código.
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
    if error.headers:  # p. ej. el encabezado Allow en un 405
        respuesta.headers.update(error.headers)
    return respuesta


async def manejar_validacion(request: Request, error: RequestValidationError) -> JSONResponse:
    errores = convertir_errores(list(error.errors()))
    return respuesta_error(
        status.HTTP_422_UNPROCESSABLE_CONTENT, armar_detalle(errores), errores=errores
    )


async def manejar_integridad(request: Request, error: IntegrityError) -> JSONResponse:
    # Red de seguridad: las reglas se revisan antes de escribir en la base y los
    # choques por peticiones simultáneas (RN09, RN13) los resuelven los servicios.
    registro.warning("Conflicto de integridad en la base de datos: %s", error.orig)
    return respuesta_error(status.HTTP_409_CONFLICT, "Los datos chocan con un registro que ya existe")


async def manejar_dato_no_admitido(request: Request, error: DataError) -> JSONResponse:
    # Red de seguridad: un valor que PostgreSQL no admite (p. ej. un número que
    # no cabe en INTEGER) es culpa de la petición, no una caída de la base.
    registro.warning("Dato no admitido por la base de datos: %s", error.orig)
    return respuesta_error(
        status.HTTP_422_UNPROCESSABLE_CONTENT,
        "Datos no válidos: hay un valor que la base de datos no admite",
        errores=[],
    )


async def manejar_base_de_datos(request: Request, error: SQLAlchemyError) -> JSONResponse:
    # La traza completa queda en la consola del servidor para depurar, pero al
    # cliente sólo le llega un mensaje claro (nunca detalles internos).
    registro.error("Error de base de datos en %s %s", request.method, request.url.path, exc_info=error)
    # getattr: sólo los errores que vienen de PostgreSQL traen .orig.
    if isinstance(getattr(error, "orig", None), QueryCanceled):  # pasó el statement_timeout de database.py
        detalle = "La base de datos tardó demasiado en responder; intenta de nuevo"
    elif isinstance(error, (OperationalError, InterfaceError)):
        detalle = "No se pudo conectar con la base de datos"
    else:
        detalle = "Ocurrió un error en la base de datos"
    return respuesta_error(status.HTTP_503_SERVICE_UNAVAILABLE, detalle)


async def manejar_error_inesperado(request: Request, error: Exception) -> JSONResponse:
    # Último recurso: un error de programación. También responde JSON en español.
    registro.error("Error inesperado en %s %s", request.method, request.url.path, exc_info=error)
    return respuesta_error(status.HTTP_500_INTERNAL_SERVER_ERROR, "Ocurrió un error interno en el servidor")


def registrar_manejadores(app: FastAPI) -> None:
    """Conecta los manejadores con la aplicación (se llama desde main.py)."""
    app.add_exception_handler(ErrorDeNegocio, manejar_error_de_negocio)
    app.add_exception_handler(StarletteHTTPException, manejar_http)
    app.add_exception_handler(RequestValidationError, manejar_validacion)
    app.add_exception_handler(IntegrityError, manejar_integridad)
    app.add_exception_handler(DataError, manejar_dato_no_admitido)
    app.add_exception_handler(SQLAlchemyError, manejar_base_de_datos)
    app.add_exception_handler(Exception, manejar_error_inesperado)
