"""Siembra datos de ejemplo para la demo: 3 usuarios y 6 huellas con foto.

Uso (desde backend/, después de crear las tablas con sql/schema.sql):

    ~/.venvs/huellas-backend/bin/python -m scripts.sembrar

Se puede correr varias veces sin duplicar nada: cada huella tiene un UUID fijo,
así que la regla RN13 devuelve la que ya existía. Las fotos se vuelven a generar
y reemplazan a las anteriores.

Los datos pasan por los mismos servicios que usa la API, así que también
cumplen todas las reglas de negocio. Las imágenes se dibujan aquí con Pillow
(degradados y figuras simples): no hay fotos con derechos de autor.
"""

import uuid
from dataclasses import dataclass
from datetime import datetime
from io import BytesIO

from PIL import Image, ImageDraw, ImageFont

from app.config import configuracion
from app.database import SessionLocal
from app.schemas import HuellaEntrada
from app.servicios import fotos as servicio_fotos
from app.servicios import huellas as servicio_huellas
from app.servicios import usuarios as servicio_usuarios

ALIAS = ["enrique", "rodrigo", "diego_demo"]

Color = tuple[int, int, int]


@dataclass(frozen=True)
class HuellaDemo:
    uuid_cliente: str
    alias: str
    titulo: str
    contenido: str
    fecha: str
    # Coordenadas aproximadas de lugares reales, ya redondeadas a 3 decimales (RN05).
    latitud: float
    longitud: float
    animo: str
    calificacion: int
    # Para dibujar la imagen: cielo arriba, cielo abajo, suelo y figura.
    cielo: tuple[Color, Color]
    suelo: Color
    figura: str


HUELLAS = [
    HuellaDemo(
        "8f1c2a10-0000-4000-8000-000000000001", "rodrigo",
        "Atardecer en el malecón de Progreso",
        "Caminamos por el malecón hasta que se ocultó el sol. El muelle parecía no terminar nunca.",
        "2026-10-18T18:40:00", 21.285, -89.665, "feliz", 10,
        ((255, 140, 66), (255, 214, 140)), (40, 110, 160), "sol",
    ),
    HuellaDemo(
        "8f1c2a10-0000-4000-8000-000000000002", "enrique",
        "Café en Paseo de Montejo",
        "Tarde tranquila viendo pasar las calesas frente a las casonas.",
        "2026-10-25T17:15:00", 20.991, -89.619, "tranquilo", 8,
        ((120, 180, 230), (200, 230, 250)), (150, 150, 140), "edificios",
    ),
    HuellaDemo(
        "8f1c2a10-0000-4000-8000-000000000003", "diego_demo",
        "Flamencos en Celestún",
        "Salimos en lancha por la ría y vimos cientos de flamencos rosas.",
        "2026-11-01T09:30:00", 20.859, -90.399, "feliz", 9,
        ((150, 200, 240), (240, 200, 210)), (60, 140, 130), "flamencos",
    ),
    HuellaDemo(
        "8f1c2a10-0000-4000-8000-000000000004", "enrique",
        "Subida bajo el sol en Uxmal",
        "Mucho calor y muchos escalones, pero la vista desde arriba valió la pena.",
        "2026-11-08T12:10:00", 20.359, -89.771, "cansado", 6,
        ((90, 160, 230), (190, 220, 245)), (110, 150, 70), "piramide",
    ),
    HuellaDemo(
        "8f1c2a10-0000-4000-8000-000000000005", "diego_demo",
        "Domingo en la Plaza Grande",
        "Música, marquesitas y gente por todos lados frente a la Catedral.",
        "2026-11-15T19:00:00", 20.967, -89.624, "neutral", 7,
        ((40, 50, 110), (120, 90, 150)), (120, 110, 100), "edificios",
    ),
    HuellaDemo(
        "8f1c2a10-0000-4000-8000-000000000006", "rodrigo",
        "Tarde de lluvia en Izamal",
        "Se nos mojó todo el paseo por el convento amarillo. Otro día volvemos.",
        "2026-11-22T16:20:00", 20.931, -89.018, "triste", 4,
        ((110, 120, 135), (170, 175, 185)), (215, 180, 60), "lluvia",
    ),
]


# ----------------------------------------------------------------------------
# Dibujo de las imágenes de ejemplo
# ----------------------------------------------------------------------------
ANCHO, ALTO = 1200, 900  # más grande que 800 px, para que se vea la reducción (RN12)
HORIZONTE = int(ALTO * 0.68)


def degradado(arriba: Color, abajo: Color) -> Image.Image:
    imagen = Image.new("RGB", (ANCHO, ALTO))
    dibujo = ImageDraw.Draw(imagen)
    for y in range(HORIZONTE):
        t = y / HORIZONTE
        color = tuple(round(a + (b - a) * t) for a, b in zip(arriba, abajo))
        dibujo.line([(0, y), (ANCHO, y)], fill=color)
    return imagen


def dibujar_figura(dibujo: ImageDraw.ImageDraw, figura: str) -> None:
    if figura == "sol":  # medio sol ocultándose en el horizonte
        dibujo.pieslice([480, HORIZONTE - 120, 720, HORIZONTE + 120], 180, 360, fill=(255, 230, 120))
    elif figura == "edificios":
        for i, x in enumerate(range(60, ANCHO, 180)):
            alto = 160 + (i % 3) * 70
            dibujo.rectangle([x, HORIZONTE - alto, x + 140, HORIZONTE], fill=(235, 225, 205))
            dibujo.rectangle([x + 50, HORIZONTE - 70, x + 90, HORIZONTE], fill=(120, 90, 60))
    elif figura == "piramide":
        for escalon in range(7):
            mitad = 330 - escalon * 42
            arriba = HORIZONTE - (escalon + 1) * 45
            dibujo.rectangle([600 - mitad, arriba, 600 + mitad, arriba + 45], fill=(200, 185, 150))
    elif figura == "flamencos":  # parados en el agua de la laguna
        for x in range(150, ANCHO - 100, 130):
            y = HORIZONTE + 40 + (x % 3) * 25
            dibujo.ellipse([x, y - 60, x + 70, y - 20], fill=(245, 130, 160))
            dibujo.line([(x + 35, y - 20), (x + 35, y + 40)], fill=(200, 90, 120), width=5)
    elif figura == "lluvia":
        for x in range(0, ANCHO, 40):
            for y in range((x * 7) % 60, HORIZONTE, 90):
                dibujo.line([(x, y), (x - 12, y + 35)], fill=(210, 220, 235), width=3)


def fuente_titulo() -> ImageFont.FreeTypeFont | ImageFont.ImageFont:
    """Una fuente del sistema con acentos; si no hay, la de Pillow (sin acentos)."""
    for ruta in (
        "/System/Library/Fonts/Supplemental/Arial Unicode.ttf",  # macOS
        "/System/Library/Fonts/Helvetica.ttc",
        "/usr/share/fonts/truetype/dejavu/DejaVuSans.ttf",  # Linux
    ):
        try:
            return ImageFont.truetype(ruta, 54)
        except OSError:
            continue
    return ImageFont.load_default(size=54)


def generar_imagen(huella: HuellaDemo) -> bytes:
    imagen = degradado(*huella.cielo)
    dibujo = ImageDraw.Draw(imagen)
    dibujo.rectangle([0, HORIZONTE, ANCHO, ALTO], fill=huella.suelo)
    dibujar_figura(dibujo, huella.figura)

    # Título en una franja oscura semitransparente.
    franja = Image.new("RGBA", (ANCHO, 120), (0, 0, 0, 120))
    imagen.paste(franja, (0, ALTO - 140), franja)
    dibujo.text((40, ALTO - 112), huella.titulo, font=fuente_titulo(), fill="white")

    salida = BytesIO()
    imagen.save(salida, "PNG")
    return salida.getvalue()


# ----------------------------------------------------------------------------
# Sembrado
# ----------------------------------------------------------------------------
def sembrar() -> None:
    with SessionLocal() as db:
        ids = {}
        for alias in ALIAS:
            usuario, creado = servicio_usuarios.registrar_o_recuperar(db, alias)
            ids[alias] = usuario.id
            print(f"Usuario {alias:<11} id={usuario.id:<3} {'creado' if creado else 'ya existía'}")

        for demo in HUELLAS:
            datos = HuellaEntrada(
                uuid_cliente=uuid.UUID(demo.uuid_cliente),
                usuario_id=ids[demo.alias],
                titulo=demo.titulo,
                contenido=demo.contenido,
                fecha=datetime.fromisoformat(demo.fecha),
                latitud=demo.latitud,
                longitud=demo.longitud,
                animo=demo.animo,
                calificacion=demo.calificacion,
            )
            huella, creada = servicio_huellas.registrar_huella(db, datos)
            huella = servicio_fotos.guardar_foto(db, huella.id, huella.usuario_id, generar_imagen(demo))
            estado = "creada" if creada else "ya existía"
            print(f"Huella id={huella.id:<3} {estado:<10} foto {huella.foto.ancho}x{huella.foto.alto}  {demo.titulo}")

    print(f"Listo. Fotos en {configuracion.CARPETA_FOTOS}")


if __name__ == "__main__":
    sembrar()
