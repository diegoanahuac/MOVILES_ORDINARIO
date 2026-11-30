"""Genera integration_test/demo_fotos.dart: las "fotos" de la galería simulada
del recorrido en el simulador (cámara y galería se simulan con MediaDemo).

Son ilustraciones planas de lugares de Yucatán dibujadas aquí con Pillow, del
mismo estilo que las imágenes del sembrado del servidor (backend/scripts/
sembrar.py): no hay fotos de terceros ni imágenes con derechos de autor.

Uso (desde la raíz del proyecto, con el Pillow del entorno del servidor):

    ~/.venvs/huellas-backend/bin/python integration_test/generar_demo_fotos.py

Cada imagen mide 1600 x 1200 (4:3, como las fotos del iPhone) y se dibuja al
doble de tamaño para suavizar los bordes.
"""

import base64
import math
import random
from io import BytesIO
from pathlib import Path

from PIL import Image, ImageDraw, ImageFilter

ANCHO, ALTO = 1600, 1200
ESCALA = 2  # se dibuja a 3200 x 2400 y se reduce
W, H = ANCHO * ESCALA, ALTO * ESCALA
SALIDA = Path(__file__).with_name("demo_fotos.dart")

Color = tuple[int, int, int]


def mezclar(a: Color, b: Color, t: float) -> Color:
    return tuple(round(x + (y - x) * t) for x, y in zip(a, b))


def degradado_vertical(imagen: Image.Image, caja, arriba: Color, abajo: Color) -> None:
    x0, y0, x1, y1 = caja
    dibujo = ImageDraw.Draw(imagen)
    alto = max(1, y1 - y0)
    for y in range(y0, y1):
        dibujo.line([(x0, y), (x1, y)], fill=mezclar(arriba, abajo, (y - y0) / alto))


def capa() -> tuple[Image.Image, ImageDraw.ImageDraw]:
    imagen = Image.new("RGBA", (W, H), (0, 0, 0, 0))
    return imagen, ImageDraw.Draw(imagen)


def pegar(base: Image.Image, encima: Image.Image, desenfoque: float = 0) -> None:
    if desenfoque:
        encima = encima.filter(ImageFilter.GaussianBlur(desenfoque))
    base.alpha_composite(encima)


def borde_irregular(cx, cy, rx, ry, puntos=90, ruido=0.08, semilla=1):
    azar = random.Random(semilla)
    fase = [azar.uniform(0, math.tau) for _ in range(4)]
    salida = []
    for i in range(puntos):
        a = math.tau * i / puntos
        r = 1 + ruido * (math.sin(3 * a + fase[0]) * 0.6 + math.sin(7 * a + fase[1]) * 0.3
                         + azar.uniform(-0.25, 0.25))
        salida.append((cx + math.cos(a) * rx * r, cy + math.sin(a) * ry * r))
    return salida


def copa(dibujo, x, y, r, color, semilla):
    """Copa de árbol: varios círculos encimados."""
    azar = random.Random(semilla)
    for _ in range(7):
        dx, dy = azar.uniform(-r * 0.7, r * 0.7), azar.uniform(-r * 0.45, r * 0.3)
        rr = r * azar.uniform(0.45, 0.75)
        tono = mezclar(color, (20, 60, 25), azar.uniform(0, 0.35))
        dibujo.ellipse([x + dx - rr, y + dy - rr, x + dx + rr, y + dy + rr], fill=tono)


def selva(dibujo, y_base, alto, colores, semilla, densidad=26):
    """Franja de selva: hileras de copas de árbol de atrás hacia adelante."""
    azar = random.Random(semilla)
    for fila, color in enumerate(colores):
        y = y_base + fila * alto / len(colores)
        for i in range(densidad):
            x = (i + azar.uniform(-0.3, 0.3)) * W / (densidad - 2)
            copa(dibujo, x, y, azar.uniform(0.6, 1.0) * alto / 2.2, color, azar.randint(0, 9999))


def nubes(dibujo, lista, color=(255, 255, 255, 235)):
    for x, y, s in lista:
        for dx, dy, r in [(-1.1, 0.2, 0.75), (-0.4, -0.2, 1.0), (0.5, -0.1, 0.9), (1.2, 0.25, 0.65)]:
            rr = r * s
            dibujo.ellipse([x + dx * s - rr, y + dy * s - rr, x + dx * s + rr, y + dy * s + rr],
                           fill=color)
        dibujo.rectangle([x - 1.6 * s, y + 0.1 * s, x + 1.6 * s, y + 0.75 * s], fill=color)


def personas(dibujo, lista, color=(45, 40, 40)):
    for x, y, h in lista:
        dibujo.ellipse([x - h * 0.09, y - h, x + h * 0.09, y - h * 0.82], fill=color)
        dibujo.rounded_rectangle([x - h * 0.12, y - h * 0.8, x + h * 0.12, y - h * 0.35],
                                 radius=h * 0.06, fill=color)
        dibujo.rectangle([x - h * 0.09, y - h * 0.4, x - h * 0.02, y], fill=color)
        dibujo.rectangle([x + h * 0.02, y - h * 0.4, x + h * 0.09, y], fill=color)


# ---------------------------------------------------------------------------
# Escenas
# ---------------------------------------------------------------------------
def cenote() -> Image.Image:
    """Cenote Zací: boca grande con cielo, paredes de roca, raíces y agua turquesa."""
    img = Image.new("RGBA", (W, H))
    degradado_vertical(img, (0, 0, W, H), (120, 190, 235), (205, 235, 250))
    capa_nubes, d = capa()
    nubes(d, [(900, 380, 160), (2300, 300, 130)])
    pegar(img, capa_nubes, 6)

    # Selva en el borde de la boca.
    capa_selva, d = capa()
    selva(d, 640, 380, [(70, 130, 60), (45, 105, 45)], 3, densidad=22)
    pegar(img, capa_selva)

    # Roca: todo menos la boca (un óvalo irregular arriba).
    roca = Image.new("RGBA", (W, H), (0, 0, 0, 0))
    mascara = Image.new("L", (W, H), 255)
    ImageDraw.Draw(mascara).polygon(borde_irregular(W / 2, 520, 1450, 620, semilla=4), fill=0)
    textura = Image.new("RGBA", (W, H))
    degradado_vertical(textura, (0, 0, W, H), (150, 120, 90), (70, 55, 45))
    dt = ImageDraw.Draw(textura)
    azar = random.Random(5)
    for _ in range(260):  # vetas y manchas de la piedra caliza
        x, y = azar.uniform(0, W), azar.uniform(500, H)
        r = azar.uniform(20, 120)
        tono = mezclar((120, 95, 70), (60, 48, 40), azar.uniform(0, 1))
        dt.ellipse([x - r * 1.8, y - r * 0.5, x + r * 1.8, y + r * 0.5], fill=tono)
    roca.paste(textura, (0, 0), mascara)
    pegar(img, roca)

    # Agua turquesa abajo, con reflejo claro.
    agua, d = capa()
    for y in range(1500, H):
        t = (y - 1500) / (H - 1500)
        d.line([(0, y), (W, y)], fill=mezclar((60, 190, 190), (10, 95, 110), t) + (255,))
    pegar(img, agua)
    reflejo, d = capa()
    d.ellipse([700, 1540, 2500, 1820], fill=(170, 240, 235, 150))
    for i in range(14):
        y = 1600 + i * 55
        d.line([(900 + i * 20, y), (2300 - i * 25, y)], fill=(210, 250, 245, 110), width=6)
    pegar(img, reflejo, 10)

    # Borde de roca sobre el agua.
    orilla, d = capa()
    d.polygon([(0, 1420), (500, 1470), (900, 1520), (1300, 1500), (1900, 1530), (2500, 1490),
               (3200, 1440), (3200, 1560), (0, 1560)], fill=(85, 68, 55, 255))
    pegar(img, orilla)

    # Rayos de luz desde la boca.
    luz, d = capa()
    for x0, x1 in [(1150, 1000), (1550, 1500), (1950, 2050)]:
        d.polygon([(x0 - 60, 700), (x0 + 60, 700), (x1 + 220, 1700), (x1 - 220, 1700)],
                  fill=(255, 255, 230, 50))
    pegar(img, luz, 30)

    # Raíces y lianas que cuelgan del borde.
    raices, d = capa()
    azar = random.Random(8)
    for i in range(34):
        x = 300 + i * 78 + azar.uniform(-30, 30)
        y0 = 560 + abs(x - W / 2) * 0.28 + azar.uniform(-40, 40)
        largo = azar.uniform(450, 1050)
        puntos = [(x + math.sin(k / 3 + i) * 14, y0 + k * largo / 20) for k in range(21)]
        d.line(puntos, fill=(55, 75, 35, 255) if i % 3 else (95, 70, 45, 255),
               width=int(azar.uniform(6, 14)))
    pegar(img, raices)

    # Plataforma de madera y un par de nadadores.
    detalles, d = capa()
    d.rectangle([150, 1380, 760, 1430], fill=(120, 80, 45))
    for x in (190, 400, 610, 720):
        d.rectangle([x, 1430, x + 22, 1560], fill=(90, 60, 35))
    personas(d, [(420, 1380, 150)], color=(40, 35, 35))
    for x, y in [(1500, 1690), (1780, 1640)]:
        d.ellipse([x - 26, y - 26, x + 26, y + 26], fill=(60, 45, 40))
        d.ellipse([x - 70, y + 8, x + 70, y + 30], fill=(140, 230, 225, 200))
    pegar(img, detalles)
    return img


def catedral() -> Image.Image:
    """Parque principal de Valladolid al anochecer, frente a San Servasio."""
    img = Image.new("RGBA", (W, H))
    degradado_vertical(img, (0, 0, W, 1700), (40, 45, 95), (235, 140, 95))
    estrellas, d = capa()
    azar = random.Random(11)
    for _ in range(60):
        x, y = azar.uniform(0, W), azar.uniform(0, 600)
        d.ellipse([x - 4, y - 4, x + 4, y + 4], fill=(255, 250, 220, 200))
    pegar(img, estrellas)

    iglesia, d = capa()
    crema, sombra, ocre = (240, 225, 195), (205, 185, 150), (200, 140, 70)
    # Cuerpo central y dos torres.
    d.rectangle([900, 900, 2300, 1720], fill=crema)
    for x in (700, 2050):
        d.rectangle([x, 560, x + 450, 1720], fill=crema)
        d.rectangle([x + 40, 420, x + 410, 600], fill=sombra)
        d.rectangle([x + 90, 300, x + 360, 440], fill=crema)
        d.polygon([(x + 90, 300), (x + 225, 170), (x + 360, 300)], fill=ocre)
        for k in range(2):  # campanarios
            d.rounded_rectangle([x + 120 + k * 120, 460, x + 200 + k * 120, 590], radius=40,
                                fill=(70, 55, 60))
        d.rectangle([x, 820, x + 450, 850], fill=ocre)
    d.polygon([(1150, 900), (1600, 640), (2050, 900)], fill=sombra)
    d.rectangle([900, 880, 2300, 910], fill=ocre)
    # Portada.
    d.rounded_rectangle([1430, 1180, 1770, 1720], radius=170, fill=(95, 60, 45))
    d.rounded_rectangle([1470, 1220, 1730, 1720], radius=130, fill=(255, 200, 120))
    for x in (1050, 2040):
        d.rounded_rectangle([x, 1100, x + 110, 1300], radius=55, fill=(255, 205, 130))
    pegar(img, iglesia)

    brillo, d = capa()
    d.ellipse([1300, 1100, 1900, 1800], fill=(255, 190, 110, 90))
    pegar(img, brillo, 60)

    # Plaza: piso, árboles, faroles y gente.
    plaza, d = capa()
    d.rectangle([0, 1700, W, H], fill=(150, 125, 105))
    for i in range(9):
        y = 1760 + i * 75
        d.line([(0, y), (W, y)], fill=(135, 112, 95), width=4)
    for x in (260, 2950):
        d.rectangle([x - 30, 1350, x + 30, 1900], fill=(70, 50, 40))
        copa(d, x, 1250, 330, (40, 90, 50), int(x))
    for x in (620, 1150, 2050, 2580):
        d.rectangle([x - 10, 1500, x + 10, 1950], fill=(40, 35, 35))
        d.ellipse([x - 45, 1440, x + 45, 1530], fill=(255, 225, 150))
    # Carrito de marquesitas.
    d.rounded_rectangle([2150, 1880, 2620, 2120], radius=20, fill=(200, 60, 50))
    d.rectangle([2130, 1830, 2640, 1880], fill=(250, 240, 230))
    d.ellipse([2200, 2100, 2290, 2190], fill=(30, 30, 30))
    d.ellipse([2480, 2100, 2570, 2190], fill=(30, 30, 30))
    personas(d, [(500, 2150, 330), (760, 2180, 300), (1350, 2120, 280), (1900, 2200, 340),
                 (2800, 2180, 320), (1050, 2250, 360)])
    pegar(img, plaza)
    luces, d = capa()
    for x in (620, 1150, 2050, 2580):
        d.ellipse([x - 160, 1330, x + 160, 1640], fill=(255, 210, 120, 80))
    pegar(img, luces, 40)
    return img


def ek_balam() -> Image.Image:
    """Acrópolis de Ek Balam sobre la selva."""
    img = Image.new("RGBA", (W, H))
    degradado_vertical(img, (0, 0, W, H), (70, 150, 230), (200, 230, 250))
    c, d = capa()
    nubes(d, [(600, 420, 150), (1900, 300, 190), (2850, 520, 120)])
    pegar(img, c, 5)

    piramide, d = capa()
    piedra, piedra_oscura = (190, 180, 160), (150, 140, 125)
    base, cima, escalones = 2050, 700, 8
    for k in range(escalones):
        y1 = base - k * (base - cima) / escalones
        y0 = y1 - (base - cima) / escalones
        mitad = 1450 - k * 120
        d.rectangle([W / 2 - mitad, y0, W / 2 + mitad, y1], fill=piedra if k % 2 else piedra_oscura)
        d.line([(W / 2 - mitad, y0), (W / 2 + mitad, y0)], fill=(120, 112, 100), width=8)
    # Escalinata central.
    d.polygon([(W / 2 - 330, base), (W / 2 + 330, base), (W / 2 + 160, cima), (W / 2 - 160, cima)],
              fill=(215, 205, 185))
    for k in range(40):
        y = cima + k * (base - cima) / 40
        mitad = 160 + (330 - 160) * k / 40
        d.line([(W / 2 - mitad, y), (W / 2 + mitad, y)], fill=(170, 160, 140), width=6)
    # Templo de arriba y hierba sobre la piedra.
    d.rectangle([W / 2 - 300, cima - 200, W / 2 + 300, cima], fill=piedra_oscura)
    d.rectangle([W / 2 - 80, cima - 150, W / 2 + 80, cima], fill=(70, 60, 55))
    azar = random.Random(21)
    for _ in range(140):
        x, y = azar.uniform(400, 2800), azar.uniform(cima, base)
        if abs(x - W / 2) < 360:
            continue
        r = azar.uniform(18, 50)
        d.ellipse([x - r, y - r * 0.6, x + r, y + r * 0.6], fill=(95, 140, 70))
    personas(d, [(W / 2 - 40, 1500, 95), (W / 2 + 70, 1250, 85), (W / 2 - 20, 1000, 75)],
             color=(60, 50, 60))
    pegar(img, piramide)

    s, d = capa()
    selva(d, 1900, 700, [(60, 120, 55), (40, 95, 40), (30, 75, 35)], 22, densidad=24)
    pegar(img, s)
    return img


def calzada() -> Image.Image:
    """Calzada de los Frailes: calle de fachadas de colores hacia el convento."""
    img = Image.new("RGBA", (W, H))
    degradado_vertical(img, (0, 0, W, H), (110, 170, 230), (250, 215, 170))
    fuga = (W / 2, 1180)
    calle, d = capa()
    # Calle empedrada que converge al punto de fuga.
    d.polygon([(0, H), (W, H), (fuga[0] + 120, fuga[1] + 80), (fuga[0] - 120, fuga[1] + 80)],
              fill=(165, 150, 135))
    for k in range(1, 18):
        t = (k / 18) ** 1.8
        y = fuga[1] + 80 + (H - fuga[1] - 80) * t
        mitad = 120 + (W / 2 - 120) * t
        d.line([(fuga[0] - mitad, y), (fuga[0] + mitad, y)], fill=(140, 125, 112), width=5)
    # Banquetas.
    for lado in (-1, 1):
        d.polygon([(fuga[0] + lado * 120, fuga[1] + 80), (fuga[0] + lado * 160, fuga[1] + 80),
                   (W / 2 + lado * W / 2 + lado * 400, H), (W / 2 + lado * W / 2, H)],
                  fill=(205, 195, 180))
    pegar(img, calle)

    # Convento al fondo.
    convento, d = capa()
    d.rectangle([fuga[0] - 260, fuga[1] - 330, fuga[0] + 260, fuga[1] + 80], fill=(215, 195, 160))
    d.polygon([(fuga[0] - 140, fuga[1] - 330), (fuga[0], fuga[1] - 470), (fuga[0] + 140, fuga[1] - 330)],
              fill=(200, 175, 140))
    d.rounded_rectangle([fuga[0] - 60, fuga[1] - 120, fuga[0] + 60, fuga[1] + 80], radius=60,
                        fill=(110, 80, 60))
    pegar(img, convento)

    # Fachadas en perspectiva a los dos lados.
    fachadas, d = capa()
    colores = [(240, 190, 60), (220, 110, 80), (90, 160, 200), (235, 140, 170), (130, 190, 130),
               (245, 215, 120)]
    for lado in (-1, 1):
        for k in range(6):
            t0, t1 = (k / 6) ** 1.6, ((k + 1) / 6) ** 1.6
            x0 = fuga[0] + lado * (170 + (W / 2 - 170) * (1 - t0))
            x1 = fuga[0] + lado * (170 + (W / 2 - 170) * (1 - t1))
            if lado < 0:
                x0 = fuga[0] - (fuga[0] - 0) * (1 - t0) - 170 * t0
                x1 = fuga[0] - (fuga[0] - 0) * (1 - t1) - 170 * t1
            # Más altas adelante (cerca de quien mira) que al fondo.
            alto0, alto1 = 1900 * (1 - t0) + 300 * t0, 1900 * (1 - t1) + 300 * t1
            base0 = H - (H - fuga[1] - 80) * t0
            base1 = H - (H - fuga[1] - 80) * t1
            color = colores[(k + (0 if lado < 0 else 3)) % len(colores)]
            d.polygon([(x0, base0), (x1, base1), (x1, base1 - alto1), (x0, base0 - alto0)], fill=color)
            # Puerta y ventana enrejada.
            xm = (x0 + x1) / 2
            d.polygon([(xm - (x1 - x0) * 0.12, base0 - (base0 - base1) * 0.4),
                       (xm + (x1 - x0) * 0.12, base0 - (base0 - base1) * 0.6),
                       (xm + (x1 - x0) * 0.12, base0 - alto0 * 0.45),
                       (xm - (x1 - x0) * 0.12, base0 - alto0 * 0.42)], fill=(110, 75, 55))
            d.line([(x0, base0 - alto0), (x1, base1 - alto1)], fill=(255, 255, 255), width=14)
    # Faroles.
    for lado in (-1, 1):
        for t in (0.15, 0.45):
            x = fuga[0] + lado * (W / 2 - 200) * (1 - t)
            y = H - (H - fuga[1]) * t
            alto = 1100 * (1 - t) + 200 * t
            d.rectangle([x - 10 * (1 - t) - 4, y - alto, x + 10 * (1 - t) + 4, y], fill=(40, 40, 40))
            d.ellipse([x - 40 * (1 - t) - 10, y - alto - 60 * (1 - t) - 15,
                       x + 40 * (1 - t) + 10, y - alto + 10], fill=(255, 230, 160))
    personas(d, [(fuga[0] - 220, 1700, 260), (fuga[0] + 150, 1550, 190), (fuga[0] + 40, 1400, 120)])
    pegar(img, fachadas)
    return img


def izamal() -> Image.Image:
    """Arcos amarillos del convento de Izamal al atardecer."""
    img = Image.new("RGBA", (W, H))
    degradado_vertical(img, (0, 0, W, H), (250, 150, 90), (255, 215, 150))
    sol, d = capa()
    d.ellipse([2350, 300, 2750, 700], fill=(255, 240, 190, 255))
    pegar(img, sol, 8)
    c, d = capa()
    nubes(d, [(700, 380, 140), (1700, 250, 110)], color=(255, 200, 170, 200))
    pegar(img, c, 6)

    arcos, d = capa()
    amarillo, amarillo_sombra, blanco = (240, 185, 40), (205, 150, 30), (250, 245, 235)
    d.rectangle([0, 900, W, 1800], fill=amarillo)
    d.rectangle([0, 860, W, 920], fill=blanco)
    ancho_arco, separacion = 300, 120
    x = 80
    while x < W:
        d.rectangle([x, 1150, x + ancho_arco, 1800], fill=amarillo_sombra)
        d.pieslice([x, 1000, x + ancho_arco, 1300], 180, 360, fill=amarillo_sombra)
        d.rectangle([x + 20, 1170, x + ancho_arco - 20, 1800], fill=(120, 85, 40))
        d.pieslice([x + 20, 1020, x + ancho_arco - 20, 1320], 180, 360, fill=(120, 85, 40))
        d.arc([x - 10, 990, x + ancho_arco + 10, 1310], 180, 360, fill=blanco, width=22)
        d.rectangle([x + ancho_arco + 10, 1150, x + ancho_arco + separacion - 10, 1800], fill=amarillo)
        d.rectangle([x + ancho_arco + 5, 1130, x + ancho_arco + separacion - 5, 1170], fill=blanco)
        x += ancho_arco + separacion
    pegar(img, arcos)

    piso, d = capa()
    d.rectangle([0, 1800, W, H], fill=(120, 165, 80))
    d.polygon([(0, 1800), (W, 1800), (W, 1880), (0, 1880)], fill=(235, 225, 200))
    for i in range(10):
        y = 1950 + i * 50
        d.line([(0, y), (W, y)], fill=(105, 150, 70), width=6)
    personas(d, [(900, 1900, 300), (1100, 1910, 280), (2400, 1930, 320)], color=(70, 45, 35))
    pegar(img, piso)
    return img


def progreso() -> Image.Image:
    """Playa de Progreso con su muelle largo."""
    img = Image.new("RGBA", (W, H))
    degradado_vertical(img, (0, 0, W, 1000), (60, 150, 230), (190, 230, 250))
    c, d = capa()
    nubes(d, [(800, 300, 170), (2200, 420, 140), (2900, 220, 100)])
    pegar(img, c, 5)
    mar, d = capa()
    for y in range(1000, 1700):
        t = (y - 1000) / 700
        d.line([(0, y), (W, y)], fill=mezclar((40, 140, 190), (80, 210, 205), t) + (255,))
    pegar(img, mar)
    olas, d = capa()
    azar = random.Random(31)
    for _ in range(120):
        x, y = azar.uniform(0, W), azar.uniform(1050, 1650)
        largo = 30 + (y - 1000) * 0.25
        d.line([(x, y), (x + largo, y)], fill=(230, 250, 250, 160), width=5)
    pegar(img, olas)

    # Muelle: de la orilla hacia el horizonte.
    muelle, d = capa()
    d.polygon([(1700, 1700), (2050, 1700), (2420, 1000), (2400, 1000)], fill=(225, 215, 200))
    for k in range(30):
        t = (k / 30) ** 1.4
        y = 1700 - 700 * t
        x = 1875 + (2410 - 1875) * t
        d.line([(x, y), (x, y + 60 * (1 - t) + 6)], fill=(120, 110, 100), width=int(14 * (1 - t)) + 3)
    pegar(img, muelle)

    arena, d = capa()
    d.polygon([(0, 1650), (900, 1620), (1800, 1680), (W, 1640), (W, H), (0, H)], fill=(240, 220, 175))
    d.polygon([(0, 1650), (900, 1620), (1800, 1680), (W, 1640), (W, 1690), (0, 1700)],
              fill=(250, 250, 240))
    # Palmera.
    d.line([(420, 2350), (480, 1900), (600, 1450)], fill=(120, 90, 60), width=60, joint="curve")
    for ang in range(0, 360, 45):
        a = math.radians(ang)
        d.line([(600, 1450), (600 + math.cos(a) * 420, 1450 + math.sin(a) * 160 + 120)],
               fill=(50, 130, 60), width=55)
    # Sombrillas y gente.
    for x, color in [(1150, (220, 70, 60)), (2700, (40, 120, 200))]:
        d.line([(x, 2150), (x, 1830)], fill=(90, 80, 70), width=14)
        d.pieslice([x - 230, 1720, x + 230, 1950], 180, 360, fill=color)
    personas(d, [(1350, 2150, 260), (1500, 2170, 240), (2500, 2200, 280)], color=(90, 60, 45))
    pegar(img, arena)
    return img


def chichen_itza() -> Image.Image:
    """El Castillo (Kukulcán) en Chichén Itzá."""
    img = Image.new("RGBA", (W, H))
    degradado_vertical(img, (0, 0, W, H), (65, 145, 225), (195, 225, 250))
    c, d = capa()
    nubes(d, [(500, 350, 130), (2700, 300, 160)])
    pegar(img, c, 5)

    p, d = capa()
    base, cima, cuerpos = 1850, 650, 9
    for k in range(cuerpos):
        y1 = base - k * (base - cima) / cuerpos
        y0 = y1 - (base - cima) / cuerpos + 6
        mitad = 1150 - k * 95
        d.rectangle([W / 2 - mitad, y0, W / 2 + mitad, y1], fill=(205, 195, 170))
        d.rectangle([W / 2 - mitad, y1 - 22, W / 2 + mitad, y1], fill=(170, 160, 140))
        # Cara lateral en sombra (da volumen).
        d.polygon([(W / 2 + mitad, y0), (W / 2 + mitad + 140, y0 + 40), (W / 2 + mitad + 140, y1 + 40),
                   (W / 2 + mitad, y1)], fill=(160, 150, 130))
    d.polygon([(W / 2 - 230, base), (W / 2 + 230, base), (W / 2 + 140, cima), (W / 2 - 140, cima)],
              fill=(220, 212, 190))
    for k in range(46):
        y = cima + k * (base - cima) / 46
        mitad = 140 + 90 * k / 46
        d.line([(W / 2 - mitad, y), (W / 2 + mitad, y)], fill=(180, 170, 150), width=5)
    d.rectangle([W / 2 - 260, cima - 260, W / 2 + 260, cima], fill=(190, 180, 155))
    d.rectangle([W / 2 - 280, cima - 290, W / 2 + 280, cima - 240], fill=(175, 165, 140))
    for x in (-150, 0, 150):
        d.rectangle([W / 2 + x - 45, cima - 200, W / 2 + x + 45, cima], fill=(80, 70, 65))
    pegar(img, p)

    pasto, d = capa()
    d.rectangle([0, 1850, W, H], fill=(110, 165, 75))
    for i in range(12):
        y = 1880 + i * 45
        d.line([(0, y), (W, y)], fill=(100, 155, 68), width=6)
    s, d2 = capa()
    selva(d2, 1700, 300, [(55, 115, 55)], 41, densidad=10)
    pegar(img, s)
    personas(d, [(700, 2150, 260), (880, 2170, 240), (2300, 2120, 230), (2500, 2200, 280)],
             color=(70, 55, 60))
    pegar(img, pasto)
    return img


ESCENAS = {
    "fotoCenoteB64": ("Cenote Zací, Valladolid", cenote),
    "fotoCatedralB64": ("Parque principal y San Servasio, Valladolid", catedral),
    "fotoEkBalamB64": ("Acrópolis de Ek Balam", ek_balam),
    "fotoCalzadaB64": ("Calzada de los Frailes, Valladolid", calzada),
    "fotoIzamalB64": ("Arcos del convento de Izamal", izamal),
    "fotoProgresoB64": ("Playa y muelle de Progreso", progreso),
    "fotoChichenB64": ("El Castillo, Chichén Itzá", chichen_itza),
}


def jpeg(imagen: Image.Image) -> bytes:
    final = imagen.convert("RGB").resize((ANCHO, ALTO), Image.LANCZOS)
    salida = BytesIO()
    final.save(salida, "JPEG", quality=88, optimize=True, progressive=True)
    return salida.getvalue()


def main() -> None:
    lineas = [
        "// Fotos de demostración para la prueba de integración (galería simulada):",
        "// ilustraciones de lugares de Yucatán dibujadas con Pillow por",
        "// integration_test/generar_demo_fotos.py. Generado automáticamente; no editar.",
        "",
    ]
    for nombre, (descripcion, dibujar) in ESCENAS.items():
        datos = jpeg(dibujar())
        print(f"{nombre:<18} {len(datos) / 1024:6.0f} KB  {descripcion}")
        lineas += [f"/// {descripcion} ({ANCHO} x {ALTO}).", f"const String {nombre} =",
                   f"    '{base64.b64encode(datos).decode()}';", ""]
    SALIDA.write_text("\n".join(lineas))
    print(f"Escrito {SALIDA} ({SALIDA.stat().st_size / 1024:.0f} KB)")


if __name__ == "__main__":
    main()
