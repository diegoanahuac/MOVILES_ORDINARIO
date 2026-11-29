"""Esquemas de Pydantic: qué datos entran y salen de la API.

Aquí se validan las reglas de negocio que dependen sólo de los datos enviados
(RN01, RN02, RN03, RN05 y RN09). Si algo no cumple, FastAPI responde 422 antes
de llegar a la base de datos. Las reglas que necesitan consultar la base
(RN08, RN13) están en app/servicios/.
"""

import re
import uuid
from datetime import datetime, timedelta
from typing import Annotated, Literal

from fastapi import Path, Request
from pydantic import BaseModel, BeforeValidator, ConfigDict, Field, field_validator, model_validator

from app.errores import ErrorDeRegla
from app.models import Huella

# Estados de ánimo válidos: los mismos que usa la app (EstadoAnimo en Dart).
Animo = Literal["feliz", "tranquilo", "neutral", "cansado", "triste"]

# RN09: de 3 a 20 letras (sin acentos), números o guion bajo.
PATRON_ALIAS = re.compile(r"[A-Za-z0-9_]{3,20}")

# RN03: tolerancia para la fecha. El teléfono y el servidor pueden estar en
# zonas horarias distintas; se acepta hasta un día "en el futuro".
TOLERANCIA_FECHA = timedelta(days=1)

# Los ids son INTEGER en PostgreSQL: un número mayor no cabe y la base lo
# rechazaría con un error. Se valida antes para responder 422 en español.
ID_MAXIMO = 2_147_483_647

# {huella_id} de las rutas /huellas/{huella_id} y /huellas/{huella_id}/foto.
IdHuella = Annotated[int, Path(ge=1, le=ID_MAXIMO, description="Id de la huella.")]


def _texto_vacio_a_nulo(valor: object) -> object:
    """Convierte "" en None, para que `?animo=` signifique "sin filtro"."""
    return None if valor == "" else valor


# Ánimo opcional para el filtro de GET /huellas.
AnimoOpcional = Annotated[Animo | None, BeforeValidator(_texto_vacio_a_nulo)]


def _rechazar_numero(valor: object) -> object:
    """La fecha debe llegar como texto ISO 8601, no como número (segundos desde 1970)."""
    if isinstance(valor, (int, float)):
        raise ErrorDeRegla("debe ser una fecha y hora en formato ISO 8601")
    return valor


# ----------------------------------------------------------------------------
# Usuarios
# ----------------------------------------------------------------------------
class UsuarioEntrada(BaseModel):
    alias: str = Field(
        description="De 3 a 20 letras, números o guion bajo (RN09).",
        examples=["diego_demo"],
    )

    @field_validator("alias")
    @classmethod
    def validar_alias(cls, alias: str) -> str:
        alias = alias.strip()
        if not PATRON_ALIAS.fullmatch(alias):
            raise ErrorDeRegla("debe tener de 3 a 20 letras, números o guion bajo")
        return alias


class UsuarioSalida(BaseModel):
    # from_attributes permite crear el esquema directamente desde el modelo de SQLAlchemy.
    model_config = ConfigDict(from_attributes=True)

    id: int
    alias: str
    creado_en: datetime


# ----------------------------------------------------------------------------
# Huellas
# ----------------------------------------------------------------------------
class HuellaEntrada(BaseModel):
    # Quita los espacios de los extremos de todos los textos antes de validarlos
    # (así "  ab  " no cuenta como un título de 6 caracteres).
    model_config = ConfigDict(str_strip_whitespace=True)

    uuid_cliente: uuid.UUID = Field(description="Identificador de la entrada generado en el teléfono (RN13).")
    # strict: un entero de verdad; no se acepta true (que valdría 1) ni "1".
    usuario_id: int = Field(
        ge=1, le=ID_MAXIMO, strict=True, description="Id del autor, devuelto por POST /usuarios."
    )
    # RN01: título de 3 a 60 caracteres y texto no vacío.
    titulo: str = Field(min_length=3, max_length=60, examples=["Atardecer en Progreso"])
    contenido: str = Field(min_length=1, examples=["Caminamos por el malecón hasta que se ocultó el sol."])
    fecha: Annotated[datetime, BeforeValidator(_rechazar_numero)] = Field(
        description="Fecha y hora del recuerdo en ISO 8601, con o sin zona horaria. No puede ser posterior a hoy (RN03).",
        examples=["2026-11-20T18:30:00"],
    )
    # RN05: el servidor redondea a 3 decimales aunque la app ya lo haya hecho.
    latitud: float | None = Field(default=None, ge=-90, le=90, examples=[21.285])
    longitud: float | None = Field(default=None, ge=-180, le=180, examples=[-89.665])
    animo: Animo = Field(examples=["feliz"])
    # RN02: calificación del día, entero de 1 a 10. strict: no acepta true,
    # "8" ni 7.0, sólo números enteros.
    calificacion: int = Field(ge=1, le=10, strict=True, examples=[9])

    @field_validator("titulo", "contenido")
    @classmethod
    def rechazar_caracter_nulo(cls, texto: str) -> str:
        # PostgreSQL no puede guardar el carácter NUL (\x00) en un texto.
        if "\x00" in texto:
            raise ErrorDeRegla("no puede contener caracteres nulos")
        return texto

    @field_validator("fecha")
    @classmethod
    def validar_fecha(cls, fecha: datetime) -> datetime:
        # La app manda la hora local sin zona ("2026-11-20T18:30:00"). Si llega
        # con zona, se pasa a la hora local del servidor para guardar todo igual
        # (la columna es TIMESTAMP sin zona).
        if fecha.tzinfo is not None:
            fecha = fecha.astimezone().replace(tzinfo=None)
        # RN03: no puede ser posterior a hoy (con la tolerancia por zona horaria).
        if fecha > datetime.now() + TOLERANCIA_FECHA:
            raise ErrorDeRegla("no puede ser posterior al día de hoy")
        return fecha

    @field_validator("latitud", "longitud")
    @classmethod
    def redondear_coordenada(cls, valor: float | None) -> float | None:
        # RN05: 3 decimales son unos 100 m; no se expone la ubicación exacta.
        return None if valor is None else round(valor, 3)

    @model_validator(mode="after")
    def validar_ubicacion_completa(self) -> "HuellaEntrada":
        # Una coordenada sola no sirve para el mapa: van las dos o ninguna.
        if (self.latitud is None) != (self.longitud is None):
            raise ErrorDeRegla("la latitud y la longitud deben enviarse juntas (las dos o ninguna)")
        return self


class HuellaSalida(BaseModel):
    id: int
    uuid_cliente: uuid.UUID
    usuario_id: int
    alias: str
    titulo: str
    contenido: str
    fecha: datetime
    latitud: float | None
    longitud: float | None
    animo: Animo
    calificacion: int
    creado_en: datetime
    foto_url: str | None = Field(
        description="URL absoluta de la foto (p. ej. http://127.0.0.1:8000/fotos/<uuid>.jpg) o null si no tiene."
    )

    @classmethod
    def desde_modelo(cls, huella: Huella, request: Request) -> "HuellaSalida":
        """Convierte el modelo de la base en la respuesta JSON.

        La URL de la foto se arma con la dirección con la que llegó la petición:
        el simulador recibe http://127.0.0.1:8000/... y el iPhone por Wi-Fi
        http://<IP-de-la-Mac>:8000/..., sin configurar nada en el servidor.
        """
        foto_url = None
        if huella.foto is not None:
            foto_url = str(request.url_for("descargar_foto", archivo=huella.foto.ruta))
        return cls(
            id=huella.id,
            uuid_cliente=huella.uuid_cliente,
            usuario_id=huella.usuario_id,
            alias=huella.usuario.alias,
            titulo=huella.titulo,
            contenido=huella.contenido,
            fecha=huella.fecha,
            latitud=huella.latitud,
            longitud=huella.longitud,
            animo=huella.animo,
            calificacion=huella.calificacion,
            creado_en=huella.creado_en,
            foto_url=foto_url,
        )


class PaginaHuellas(BaseModel):
    total: int = Field(description="Cuántas huellas cumplen el filtro (sin paginar).")
    limite: int
    desplazamiento: int
    huellas: list[HuellaSalida]


# ----------------------------------------------------------------------------
# Salud y errores
# ----------------------------------------------------------------------------
class Salud(BaseModel):
    estado: str = Field(examples=["ok"])
    base_de_datos: str = Field(examples=["ok"])
    version: str = Field(examples=["1.0"])


class ErrorRespuesta(BaseModel):
    """Forma de TODAS las respuestas de error de la API."""

    detalle: str = Field(examples=["No existe la huella 7"])


class ErrorCampo(BaseModel):
    campo: str = Field(examples=["titulo"])
    mensaje: str = Field(examples=["debe tener al menos 3 caracteres"])


class ErrorValidacion(ErrorRespuesta):
    """Respuesta 422: además del detalle, indica qué campo falló y por qué."""

    errores: list[ErrorCampo]
