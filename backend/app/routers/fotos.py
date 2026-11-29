"""Endpoints de las fotos: subir la foto de una huella y descargar imágenes."""

from typing import Annotated

from fastapi import APIRouter, File, Query, Request, UploadFile, status
from fastapi.responses import FileResponse

from app.config import configuracion
from app.database import SesionBD
from app.schemas import ID_MAXIMO, ErrorRespuesta, ErrorValidacion, HuellaSalida, IdHuella
from app.servicios import fotos as servicio

router = APIRouter(tags=["Fotos"])


@router.post(
    "/huellas/{huella_id}/foto",
    response_model=HuellaSalida,
    status_code=status.HTTP_201_CREATED,
    response_description="Huella con su foto_url",
    summary="Subir la foto de una huella",
    description=(
        "Recibe la imagen en multipart/form-data, en el campo `archivo`. Acepta JPEG o "
        "PNG de hasta 2 MB (RN12). El servidor la reduce a 800 px de lado mayor, le quita "
        "los metadatos (incluido el GPS exacto) y la guarda como JPEG. Si la huella ya "
        "tenía foto, la reemplaza. Si se envía `usuario_id` y no es el autor, responde 403."
    ),
    responses={
        403: {"model": ErrorRespuesta, "description": "No es el autor"},
        404: {"model": ErrorRespuesta, "description": "No existe la huella"},
        413: {"model": ErrorRespuesta, "description": "La foto pesa más de 2 MB (RN12)"},
        415: {"model": ErrorRespuesta, "description": "No es una imagen JPEG o PNG"},
        422: {"model": ErrorValidacion, "description": "Falta el archivo o un dato no es válido"},
    },
)
def subir_foto(
    huella_id: IdHuella,
    archivo: Annotated[UploadFile, File(description="Imagen JPEG o PNG de hasta 2 MB.")],
    request: Request,
    db: SesionBD,
    usuario_id: Annotated[
        int | None, Query(ge=1, le=ID_MAXIMO, description="Id de quien sube la foto (opcional).")
    ] = None,
) -> HuellaSalida:
    # Se lee como máximo 1 byte más que el límite: basta para saber si se pasa
    # sin cargar en memoria un archivo enorme.
    contenido = archivo.file.read(configuracion.TAMANO_MAX_FOTO + 1)
    huella = servicio.guardar_foto(db, huella_id, usuario_id, contenido)
    return HuellaSalida.desde_modelo(huella, request)


@router.get(
    "/fotos/{archivo}",
    name="descargar_foto",  # HuellaSalida.desde_modelo usa este nombre para armar foto_url
    response_class=FileResponse,
    summary="Descargar una foto",
    description="Devuelve la imagen JPEG. Sólo se aceptan nombres `<uuid>.jpg`.",
    responses={
        200: {"content": {"image/jpeg": {}}, "description": "La imagen JPEG"},
        404: {"model": ErrorRespuesta, "description": "No existe la foto"},
        # FastAPI documenta un 422 en inglés por omisión en toda ruta con parámetros;
        # se reemplaza por la forma real de nuestros errores.
        422: {"model": ErrorValidacion, "description": "Datos inválidos"},
    },
)
def descargar_foto(archivo: str) -> FileResponse:
    ruta = servicio.ruta_de_foto(archivo)
    return FileResponse(ruta, media_type="image/jpeg")
