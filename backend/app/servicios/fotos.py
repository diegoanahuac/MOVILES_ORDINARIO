"""Reglas de negocio de las fotos (RN12): validar, reducir, guardar y servir los archivos JPEG."""

import os
import re
import uuid
from io import BytesIO
from pathlib import Path

from PIL import Image, ImageOps
from sqlalchemy.orm import Session

from app.config import configuracion
from app.errores import FormatoNoPermitido, FotoMuyGrande, NoEncontrado, SinPermiso
from app.models import Foto, Huella
from app.servicios.huellas import obtener_huella

FORMATOS_PERMITIDOS = {"JPEG", "MPO", "PNG"}

PIXELES_MAX = 50_000_000

PATRON_NOMBRE_FOTO = re.compile(r"[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}\.jpg")


def guardar_foto(db: Session, huella_id: int, usuario_id: int | None, contenido: bytes) -> Huella:
    huella = obtener_huella(db, huella_id, bloquear=True)
    if usuario_id is not None and usuario_id != huella.usuario_id:
        raise SinPermiso("Sólo el autor puede subir la foto de esta huella")
    if len(contenido) > configuracion.TAMANO_MAX_FOTO:
        raise FotoMuyGrande("La foto no puede pesar más de 2 MB")

    imagen = preparar_imagen(contenido)
    jpeg = codificar_jpeg(imagen)
    nombre = f"{huella.uuid_cliente}.jpg"

    temporal = escribir_temporal(jpeg)
    try:
        foto = huella.foto or Foto()
        foto.ruta = nombre
        foto.ancho, foto.alto = imagen.size
        foto.bytes = len(jpeg)
        huella.foto = foto
        db.commit()
        os.replace(temporal, configuracion.CARPETA_FOTOS / nombre)
    finally:
        temporal.unlink(missing_ok=True)
    db.refresh(huella)
    return huella


def preparar_imagen(contenido: bytes) -> Image.Image:
    lado = configuracion.LADO_MAX_FOTO
    try:
        imagen = Image.open(BytesIO(contenido))
        if imagen.format not in FORMATOS_PERMITIDOS:
            raise FormatoNoPermitido("La foto debe ser JPEG o PNG")
        if imagen.width * imagen.height > PIXELES_MAX:
            raise FotoMuyGrande("La foto tiene demasiados píxeles")
        imagen.draft("RGB", (lado, lado))
        imagen = aplicar_orientacion(imagen)
        imagen.thumbnail((lado, lado), Image.Resampling.LANCZOS)
        return convertir_a_rgb(imagen)
    except Image.DecompressionBombError as error:
        raise FotoMuyGrande("La foto tiene demasiados píxeles") from error
    except (OSError, SyntaxError, ValueError) as error:
        raise FormatoNoPermitido("No se pudo leer la imagen; envía una foto JPEG o PNG") from error


def aplicar_orientacion(imagen: Image.Image) -> Image.Image:
    try:
        return ImageOps.exif_transpose(imagen)
    except Exception:
        return imagen


def convertir_a_rgb(imagen: Image.Image) -> Image.Image:
    if imagen.mode in ("RGBA", "LA") or (imagen.mode == "P" and "transparency" in imagen.info):
        imagen = imagen.convert("RGBA")
        fondo = Image.new("RGB", imagen.size, "white")
        fondo.paste(imagen, mask=imagen.getchannel("A"))
        return fondo
    return imagen.convert("RGB")


def codificar_jpeg(imagen: Image.Image) -> bytes:
    salida = BytesIO()
    imagen.save(salida, "JPEG", quality=85, optimize=True)
    return salida.getvalue()


def escribir_temporal(jpeg: bytes) -> Path:
    carpeta = configuracion.CARPETA_FOTOS
    carpeta.mkdir(parents=True, exist_ok=True)
    temporal = carpeta / f"{uuid.uuid4().hex}.tmp"
    try:
        temporal.write_bytes(jpeg)
    except BaseException:
        temporal.unlink(missing_ok=True)
        raise
    return temporal


def ruta_de_foto(nombre: str) -> Path:
    ruta = configuracion.CARPETA_FOTOS / nombre
    if not PATRON_NOMBRE_FOTO.fullmatch(nombre) or not ruta.is_file():
        raise NoEncontrado(f"No existe la foto {nombre}")
    return ruta
