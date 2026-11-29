"""Reglas de negocio de las fotos (RN12) y manejo de los archivos de imagen."""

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

# Formatos que se aceptan. Se revisa el contenido real del archivo con Pillow,
# no el tipo que declara el cliente (que puede venir mal o ser falso).
# MPO es un JPEG con varias imágenes (lo producen algunos iPhone y cámaras);
# Pillow lo abre como JPEG y se guarda sólo la primera.
FORMATOS_PERMITIDOS = {"JPEG", "MPO", "PNG"}

# Un PNG de 2 MB puede declarar 30 000 x 30 000 píxeles (casi todo de un color)
# y ocupar gigas de memoria al abrirlo. Una foto de iPhone tiene unos 12 MP.
PIXELES_MAX = 50_000_000

# Los archivos siempre se llaman <uuid>.jpg; cualquier otro nombre se rechaza.
PATRON_NOMBRE_FOTO = re.compile(r"[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}\.jpg")


def guardar_foto(db: Session, huella_id: int, usuario_id: int | None, contenido: bytes) -> Huella:
    """Valida, reduce y guarda la foto de una huella. Si ya tenía una, la reemplaza."""
    # Se bloquea la fila de la huella: si llegan dos subidas a la vez para la
    # misma huella (p. ej. un reintento), la segunda espera a que termine la
    # primera y después actualiza la misma fila de fotos en vez de crear otra.
    huella = obtener_huella(db, huella_id, bloquear=True)
    if usuario_id is not None and usuario_id != huella.usuario_id:
        raise SinPermiso("Sólo el autor puede subir la foto de esta huella")
    # RN12: no puede pasar de 2 MB.
    if len(contenido) > configuracion.TAMANO_MAX_FOTO:
        raise FotoMuyGrande("La foto no puede pesar más de 2 MB")

    imagen = preparar_imagen(contenido)
    jpeg = codificar_jpeg(imagen)
    # El nombre sale del UUID de la huella, nunca del que manda el cliente:
    # así nadie puede escribir fuera de la carpeta (p. ej. "../../main.py").
    nombre = f"{huella.uuid_cliente}.jpg"

    # Orden: 1) archivo temporal, 2) commit en la base, 3) renombrar al nombre
    # final. Si la base o el disco fallan, la foto anterior queda intacta y no
    # quedan archivos huérfanos ni temporales.
    temporal = escribir_temporal(jpeg)
    try:
        # Una sola fila por huella: si ya había foto se actualizan sus datos.
        foto = huella.foto or Foto()
        foto.ruta = nombre
        foto.ancho, foto.alto = imagen.size
        foto.bytes = len(jpeg)
        huella.foto = foto
        db.commit()
        os.replace(temporal, configuracion.CARPETA_FOTOS / nombre)
    finally:
        temporal.unlink(missing_ok=True)  # si ya se renombró, no hace nada
    db.refresh(huella)
    return huella


def preparar_imagen(contenido: bytes) -> Image.Image:
    """Abre la imagen, revisa el formato y la reduce a 800 px de lado mayor (RN12)."""
    lado = configuracion.LADO_MAX_FOTO
    try:
        imagen = Image.open(BytesIO(contenido))  # sólo lee el encabezado
        if imagen.format not in FORMATOS_PERMITIDOS:
            raise FormatoNoPermitido("La foto debe ser JPEG o PNG")
        if imagen.width * imagen.height > PIXELES_MAX:
            raise FotoMuyGrande("La foto tiene demasiados píxeles")
        # En JPEG, draft() decodifica directamente a un tamaño menor: más rápido
        # y con menos memoria. En PNG no hace nada.
        imagen.draft("RGB", (lado, lado))
        imagen = aplicar_orientacion(imagen)
        imagen.thumbnail((lado, lado), Image.Resampling.LANCZOS)  # sólo reduce, nunca agranda
        return convertir_a_rgb(imagen)
    except Image.DecompressionBombError as error:
        # Pillow se niega a abrir imágenes gigantes (más de ~179 MP): es el mismo
        # problema que el de PIXELES_MAX, así que recibe el mismo código (413).
        raise FotoMuyGrande("La foto tiene demasiados píxeles") from error
    except (OSError, SyntaxError, ValueError) as error:
        # Archivo que no es imagen, imagen dañada o cortada.
        raise FormatoNoPermitido("No se pudo leer la imagen; envía una foto JPEG o PNG") from error


def aplicar_orientacion(imagen: Image.Image) -> Image.Image:
    """Gira la imagen según su etiqueta EXIF de orientación.

    El iPhone guarda las fotos "acostadas" con esa etiqueta; se aplica aquí
    porque al guardar se pierden los metadatos. Si el EXIF viene dañado, Pillow
    puede lanzar casi cualquier excepción (TypeError, struct.error...). La
    orientación es sólo estética, así que en ese caso se deja la imagen sin girar.
    """
    try:
        return ImageOps.exif_transpose(imagen)
    except Exception:
        return imagen


def convertir_a_rgb(imagen: Image.Image) -> Image.Image:
    """JPEG no admite transparencia: las partes transparentes de un PNG quedan blancas."""
    if imagen.mode in ("RGBA", "LA") or (imagen.mode == "P" and "transparency" in imagen.info):
        imagen = imagen.convert("RGBA")
        fondo = Image.new("RGB", imagen.size, "white")
        fondo.paste(imagen, mask=imagen.getchannel("A"))
        return fondo
    return imagen.convert("RGB")


def codificar_jpeg(imagen: Image.Image) -> bytes:
    """Convierte la imagen en los bytes de un JPEG, en memoria.

    Se guarda sin metadatos EXIF: así también se borran las coordenadas GPS
    exactas que el iPhone mete en la foto (complementa RN05).
    """
    salida = BytesIO()
    imagen.save(salida, "JPEG", quality=85, optimize=True)
    return salida.getvalue()


def escribir_temporal(jpeg: bytes) -> Path:
    """Escribe el JPEG en un archivo temporal con nombre único dentro de CARPETA_FOTOS.

    Nombre único: dos subidas simultáneas nunca escriben el mismo temporal.
    Misma carpeta: así os.replace() lo mueve a su nombre final de golpe (atómico),
    sin que nadie vea nunca una foto a medio escribir.
    """
    carpeta = configuracion.CARPETA_FOTOS
    carpeta.mkdir(parents=True, exist_ok=True)
    temporal = carpeta / f"{uuid.uuid4().hex}.tmp"
    try:
        temporal.write_bytes(jpeg)
    except BaseException:
        temporal.unlink(missing_ok=True)  # p. ej. disco lleno: no deja basura
        raise
    return temporal


def ruta_de_foto(nombre: str) -> Path:
    """Devuelve la ruta del archivo o lanza NoEncontrado.

    Protege contra "path traversal" (p. ej. pedir ../app/config.py): sólo se
    aceptan nombres <uuid>.jpg, que no pueden salir de CARPETA_FOTOS.
    """
    ruta = configuracion.CARPETA_FOTOS / nombre
    if not PATRON_NOMBRE_FOTO.fullmatch(nombre) or not ruta.is_file():
        raise NoEncontrado(f"No existe la foto {nombre}")
    return ruta
