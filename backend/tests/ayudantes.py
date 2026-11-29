"""Funciones de apoyo para las pruebas (datos válidos e imágenes generadas)."""

import uuid
from datetime import datetime, timedelta
from io import BytesIO

from PIL import Image


def datos_huella(usuario_id: int, **cambios: object) -> dict:
    """Una huella válida; `cambios` reemplaza los campos que se quieran probar."""
    datos = {
        "uuid_cliente": str(uuid.uuid4()),
        "usuario_id": usuario_id,
        "titulo": "Atardecer en Progreso",
        "contenido": "Caminamos por el malecón hasta que se ocultó el sol.",
        "fecha": (datetime.now() - timedelta(days=2)).replace(microsecond=0).isoformat(),
        "latitud": 21.285,
        "longitud": -89.665,
        "animo": "feliz",
        "calificacion": 9,
    }
    datos.update(cambios)
    return datos


def imagen_en_bytes(
    formato: str = "JPEG", tamano: tuple[int, int] = (400, 300), modo: str = "RGB", **opciones: object
) -> bytes:
    """Genera una imagen de prueba en memoria (sin archivos externos)."""
    color = (30, 120, 200, 128) if modo == "RGBA" else (30, 120, 200)
    imagen = Image.new(modo, tamano, color)
    salida = BytesIO()
    imagen.save(salida, formato, **opciones)
    return salida.getvalue()
