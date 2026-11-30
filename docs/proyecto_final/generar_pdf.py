#!/usr/bin/env python3
"""Genera un PDF con el estilo del proyecto a partir de un Markdown sencillo.

Uso, desde esta carpeta (necesita ReportLab y Graphviz):

    pip install reportlab
    for d in *.dot; do dot -Tpng -Gdpi=200 "$d" -o "${d%.dot}.png"; done
    python3 generar_pdf.py                       # REQUISITOS.md -> Huellas2_Requisitos_y_Reglas_de_Negocio.pdf
    python3 generar_pdf.py DOCUMENTACION.md Huellas2_Documentacion.pdf

La portada se arma con el encabezado del Markdown (título, profesor, equipo y
versión). Se entiende: ## y ### (títulos), párrafos, listas con "-" o "1.",
tablas con "|", bloques de código con ```, citas con ">" (en recuadro; el
guion de los videos las usa para el texto que se lee), imágenes ![pie](archivo.png) (las
verticales, como capturas del teléfono, se acomodan de tres en tres) y la
marca <!-- salto --> para cambiar de página. La sección "Diagramas" se imprime
en hojas horizontales, una figura por hoja. Si el encabezado trae la marca
<!-- indice -->, después de la portada va una página "Contenido" con las
secciones (##) y su página. Las líneas de código que no caben se cortan.
"""

import re
import sys
import textwrap
from io import BytesIO
from pathlib import Path

from PIL import Image as ImagenPIL
from reportlab.lib import colors
from reportlab.lib.enums import TA_CENTER
from reportlab.lib.pagesizes import landscape, letter
from reportlab.lib.styles import ParagraphStyle
from reportlab.lib.units import cm
from reportlab.platypus import (
    BaseDocTemplate,
    CondPageBreak,
    Frame,
    Image,
    KeepTogether,
    NextPageTemplate,
    PageBreak,
    PageTemplate,
    Paragraph,
    Spacer,
    Table,
    XPreformatted,
    TableStyle,
)
from reportlab.platypus.tableofcontents import TableOfContents

CARPETA = Path(__file__).resolve().parent
ENTRADA = CARPETA / (sys.argv[1] if len(sys.argv) > 1 else "REQUISITOS.md")
SALIDA = CARPETA / (sys.argv[2] if len(sys.argv) > 2 else "Huellas2_Requisitos_y_Reglas_de_Negocio.pdf")
PIE = "Huellas 2.0"  # se reemplaza por "título · subtítulo" al leer el encabezado
ALTO_CAPTURA = 9.0 * cm  # alto de cada captura vertical del teléfono
# Las capturas del simulador miden 2622 px de alto; a 9 cm basta con unos
# 1100 px (unos 300 dpi). Se reducen y se guardan en JPEG dentro del PDF.
ALTO_CAPTURA_PX = 1100
# Un título de sección (## o ###) no se queda al pie de la hoja con uno o dos
# renglones: si queda menos que esto, empieza en la hoja siguiente.
TITULO_SIN_HUERFANO = 4 * cm

# Colores del documento original.
TEXTO = colors.HexColor("#1F2933")
GRIS = colors.HexColor("#5F6B7A")
AZUL = colors.HexColor("#1A5FB4")
NARANJA = colors.HexColor("#B85C38")
FONDO_ENCABEZADO = colors.HexColor("#E9EDF2")
LINEA = colors.HexColor("#D5DBE3")

FIGURAS = {
    "arquitectura.png": "Figura 1. Vista de implementación: app Flutter, servicio web FastAPI y PostgreSQL.",
    "modelo_datos.png": "Figura 2. Modelo de datos del teléfono (SQLite) y del servidor (PostgreSQL).",
    "secuencia_compartir.png": "Figura 3. Flujo de «Compartir una huella», con reintentos y bitácora.",
}
IMAGEN = re.compile(r"!\[(.*?)\]\((.+?)\)")

# Anchos relativos de columna según los encabezados de cada tabla.
ANCHOS = {
    ("ID", "Requisito", "Prioridad"): [12, 71, 17],
    ("ID", "Requisito"): [12, 88],
    ("ID", "Regla"): [12, 88],
    ("Nombre", "Tipo", "Descripción"): [26, 13, 61],
    ("Entidad", "Campos principales", "Relación"): [24, 50, 26],
    ("Tabla", "Campos principales"): [20, 80],
    ("Método y ruta", "Uso", "Respuestas"): [40, 28, 32],
    ("Criterio", "Cómo se cubre"): [25, 75],
    ("Versión", "Fecha", "Cambios"): [11, 16, 73],
    ("Video", "Tema", "Lo graba (sugerido)", "Duración"): [9, 47, 28, 16],
    ("Video", "Archivo", "Líneas"): [9, 66, 25],  # la ruta más larga cabe en un renglón
    # Tablas de DOCUMENTACION.md.
    ("ID", "Requisito", "Prioridad", "Dónde se cumple"): [8, 49, 11, 32],
    ("ID", "Requisito", "Dónde se cumple"): [9, 54, 37],
    ("ID", "Regla", "Dónde se cumple"): [9, 54, 37],
    ("Capa", "Carpeta", "Qué contiene"): [15, 25, 60],
    ("Interfaz", "Implementación", "Responsabilidad"): [25, 31, 44],
    ("Componente", "Tecnología y versión", "Para qué se usa"): [19, 41, 40],
    ("Tabla", "Columnas", "Llaves, índices y reglas"): [20, 38, 42],
    ("Clave", "Tipo", "Para qué sirve"): [22, 12, 66],
    ("Método y ruta", "Para qué sirve", "Códigos de respuesta"): [28, 38, 34],
    ("Situación", "Qué ve el usuario", "Qué puede hacer"): [22, 45, 33],
    ("Tipo de prueba", "Herramienta", "Cantidad", "Resultado"): [33, 27, 13, 27],
    ("Criterio", "Evidencia"): [21, 79],
    ("Criterio", "Puntos", "Evidencia"): [20, 9, 71],
    ("Entregable", "Dónde está"): [27, 73],
}


def estilo(nombre, **kw):
    base = dict(fontName="Helvetica", fontSize=10.5, leading=15, textColor=TEXTO)
    base.update(kw)
    return ParagraphStyle(nombre, **base)


E = {
    "h1": estilo("h1", fontName="Helvetica-Bold", fontSize=16, leading=20,
                 spaceBefore=16, spaceAfter=8, keepWithNext=1),
    "h2": estilo("h2", fontName="Helvetica-Bold", fontSize=12.5, leading=16,
                 textColor=AZUL, spaceBefore=8, spaceAfter=4, keepWithNext=1),
    "p": estilo("p", spaceAfter=6),
    "li": estilo("li", leftIndent=14, bulletIndent=4, bulletFontSize=10, spaceAfter=3),
    "celda": estilo("celda", fontSize=9, leading=12),
    "celda_enc": estilo("celda_enc", fontName="Helvetica-Bold", fontSize=9, leading=12),
    "pie_figura": estilo("pie_figura", fontSize=9, leading=15, textColor=GRIS,
                         alignment=TA_CENTER, spaceBefore=6),
    "pie_captura": estilo("pie_captura", fontSize=8, leading=10, textColor=GRIS,
                          alignment=TA_CENTER, spaceBefore=3),
    "h3": estilo("h3", fontName="Helvetica-Bold", fontSize=10.5, leading=15,
                 spaceBefore=6, spaceAfter=2, keepWithNext=1),
    "codigo": estilo("codigo", fontName="Courier", fontSize=8.5, leading=11,
                     backColor=colors.HexColor("#F4F6F8"), borderPadding=6,
                     spaceBefore=4, spaceAfter=10, leftIndent=6, rightIndent=6),
    # Citas con ">": en el guion de los videos, el texto que se lee en voz alta.
    "cita": estilo("cita", backColor=colors.HexColor("#FBF1EB"), borderPadding=7,
                   spaceBefore=6, spaceAfter=12, leftIndent=8, rightIndent=8),
    "c_uni": estilo("c_uni", fontSize=13, leading=15, textColor=GRIS, spaceAfter=6),
    "c_materia": estilo("c_materia", fontSize=12, leading=15, spaceAfter=6),
    "c_prof": estilo("c_prof", fontSize=11, leading=15, textColor=GRIS),
    "c_titulo": estilo("c_titulo", fontName="Helvetica-Bold", fontSize=34, leading=40),
    "c_sub": estilo("c_sub", fontSize=16, leading=21, textColor=NARANJA),
    "c_fase": estilo("c_fase", fontSize=12, leading=15, textColor=GRIS, spaceBefore=6),
    "c_dato": estilo("c_dato", spaceAfter=6),
    # Índice (marca <!-- indice --> en el encabezado). Otro nombre que "h1" para
    # que el título "Contenido" no aparezca dentro del propio índice.
    "indice_titulo": estilo("indice_titulo", fontName="Helvetica-Bold", fontSize=16,
                            leading=20, spaceBefore=16, spaceAfter=12),
    "indice": estilo("indice", fontSize=11, leading=20),
}


def en_linea(texto):
    """Convierte **negritas** y `código` de Markdown al marcado de ReportLab."""
    texto = texto.replace("&", "&amp;").replace("<", "&lt;").replace(">", "&gt;")
    texto = re.sub(r"\*\*(.+?)\*\*", r"<b>\1</b>", texto)
    return re.sub(r"`(.+?)`", r'<font face="Courier">\1</font>', texto)


def celdas(linea):
    return [c.strip() for c in linea.strip().strip("|").split("|")]


class CortadorDeCodigo(textwrap.TextWrapper):
    """Corta las líneas de código en los espacios y también después de cada
    coma, para que un CSV largo (sin espacios) no se parta a media palabra."""

    def _split(self, texto):
        return [c for c in re.split(r"(?<=,)|(\s+)", texto) if c]


ESTILO_TABLA = TableStyle([
    ("BACKGROUND", (0, 0), (-1, 0), FONDO_ENCABEZADO),
    ("VALIGN", (0, 0), (-1, -1), "TOP"),
    ("LINEBELOW", (0, 0), (-1, -1), 0.5, LINEA),
    ("BOX", (0, 0), (-1, -1), 0.5, LINEA),
    ("LEFTPADDING", (0, 0), (-1, -1), 6),
    ("RIGHTPADDING", (0, 0), (-1, -1), 6),
    ("TOPPADDING", (0, 0), (-1, -1), 4),
    ("BOTTOMPADDING", (0, 0), (-1, -1), 4),
])


def tabla(filas, ancho_total):
    encabezado, cuerpo = filas[0], filas[2:]  # filas[1] es la línea |---|
    pesos = ANCHOS.get(tuple(encabezado), [1] * len(encabezado))
    anchos = [ancho_total * p / sum(pesos) for p in pesos]

    def armar(filas_cuerpo):
        datos = [[Paragraph(en_linea(c), E["celda_enc"]) for c in encabezado]]
        datos += [[Paragraph(en_linea(c), E["celda"]) for c in fila] for fila in filas_cuerpo]
        t = Table(datos, colWidths=anchos, repeatRows=1)
        t.setStyle(ESTILO_TABLA)
        return t

    t = armar(cuerpo)
    # Alto del encabezado y la primera fila: lo mínimo que debe caber en la
    # hoja para que la tabla empiece ahí (ver la rama de tablas en cuerpo()).
    t.alto_inicio = armar(cuerpo[:1]).wrap(ancho_total, 10000)[1]
    return [t, Spacer(1, 8)]


def leer_encabezado(lineas):
    """Saca los datos de la portada de las líneas anteriores al primer '## '."""
    titulo, subtitulo = lineas[0].lstrip("# ").split(" · ", 1)
    meta = " ".join(l for l in lineas[1:] if l.strip() and not l.strip().startswith("<!--"))
    curso = re.search(r"de (.+?\(\w+\)), (Universidad [^.]+)\.", meta)
    profesor = re.search(r"Profesor: ([^.]+)\.", meta).group(1)
    equipo = re.search(r"Equipo: ([^.]+)\.", meta).group(1)
    integrantes = re.split(r", | y ", equipo)
    version = re.search(r"Versión ([\d.]+) · ([^·]+?) · ([^.]+)\.", meta)
    etapa = version.group(3)
    fase = re.match(r"Fase F(\d+)", etapa)
    return {
        "titulo": titulo, "subtitulo": subtitulo,
        "materia": curso.group(1), "universidad": curso.group(2),
        "profesor": profesor, "integrantes": integrantes, "equipo": equipo,
        "version": version.group(1), "fecha": version.group(2),
        "etapa": f"Fase {fase.group(1)}" if fase else etapa,
    }


def portada(d):
    return [
        Spacer(1, 3.2 * cm),
        Paragraph(d["universidad"], E["c_uni"]),
        Paragraph(d["materia"], E["c_materia"]),
        Paragraph("Profesor: " + d["profesor"], E["c_prof"]),
        Spacer(1, 1.6 * cm),
        Paragraph(d["titulo"], E["c_titulo"]),
        Paragraph(d["subtitulo"], E["c_sub"]),
        Paragraph(f"Proyecto Final · {d['etapa']}", E["c_fase"]),
        Spacer(1, 1.6 * cm),
        Paragraph("<b>Integrantes:</b> " + " · ".join(d["integrantes"]), E["c_dato"]),
        Paragraph(f"<b>Fecha:</b> {d['fecha']} · versión {d['version']}", E["c_dato"]),
        NextPageTemplate("vertical"),
        PageBreak(),
    ]


def figuras(bloques, ancho, alto):
    """Una figura por hoja horizontal, escalada para caber completa."""
    salida = []
    for i, (archivo, pie) in enumerate(bloques):
        img = Image(str(ENTRADA.parent / archivo))
        disponible = alto - 50 - (40 if i == 0 else 0)  # pie de figura y título
        escala = min(ancho / img.imageWidth, disponible / img.imageHeight)
        img.drawWidth, img.drawHeight = img.imageWidth * escala, img.imageHeight * escala
        salida.append(KeepTogether([img, Paragraph(en_linea(pie), E["pie_figura"])]))
        if i < len(bloques) - 1:
            salida.append(PageBreak())
    return salida


def captura(archivo):
    """Captura del teléfono reducida a ALTO_CAPTURA_PX y en JPEG, para que el PDF
    no pese decenas de MB. Las que ya son pequeñas se usan tal cual."""
    ruta = ENTRADA.parent / archivo
    with ImagenPIL.open(ruta) as original:
        if original.height <= ALTO_CAPTURA_PX:
            return Image(str(ruta))
        reducida = original.convert("RGB")
    reducida.thumbnail((ALTO_CAPTURA_PX, ALTO_CAPTURA_PX), ImagenPIL.Resampling.LANCZOS)
    datos = BytesIO()
    reducida.save(datos, "JPEG", quality=85, optimize=True)
    datos.seek(0)
    return Image(datos)


def imagenes(bloques, ancho):
    """Imágenes del texto: las horizontales a todo lo ancho; las verticales
    (capturas del teléfono) en filas de tres con su pie debajo."""
    salida, verticales = [], []

    def vaciar_verticales():
        for k in range(0, len(verticales), 3):
            fila = verticales[k:k + 3]
            celdas_fila = []
            for archivo, pie in fila:
                img = captura(archivo)
                escala = ALTO_CAPTURA / img.imageHeight
                img.drawWidth, img.drawHeight = img.imageWidth * escala, ALTO_CAPTURA
                celdas_fila.append([img, Paragraph(en_linea(pie), E["pie_captura"])])
            t = Table([celdas_fila], colWidths=[ancho / 3] * len(fila))
            t.setStyle(TableStyle([("VALIGN", (0, 0), (-1, -1), "TOP"),
                                   ("ALIGN", (0, 0), (-1, -1), "CENTER")]))
            salida.extend([t, Spacer(1, 8)])
        verticales.clear()

    for archivo, pie in bloques:
        img = Image(str(ENTRADA.parent / archivo))
        if img.imageHeight > img.imageWidth:
            verticales.append((archivo, pie))
            continue
        vaciar_verticales()
        escala = min(ancho / img.imageWidth, 12 * cm / img.imageHeight)
        img.drawWidth, img.drawHeight = img.imageWidth * escala, img.imageHeight * escala
        salida.append(KeepTogether([img, Paragraph(en_linea(pie), E["pie_figura"])]))
    vaciar_verticales()
    return salida


def cuerpo(lineas, ancho_vertical, ancho_horizontal, alto_horizontal):
    historia, i = [], 0
    en_diagramas = False
    while i < len(lineas):
        linea = lineas[i].rstrip()
        if not linea:
            i += 1
        elif linea.startswith("## "):
            titulo = linea[3:]
            if titulo.endswith("Diagramas"):
                historia += [NextPageTemplate("horizontal"), PageBreak()]
                en_diagramas = True
            elif en_diagramas:
                historia += [NextPageTemplate("vertical"), PageBreak()]
                en_diagramas = False
            else:
                historia.append(CondPageBreak(TITULO_SIN_HUERFANO))
            historia.append(Paragraph(en_linea(titulo), E["h1"]))
            i += 1
        elif linea.startswith("### "):
            historia += [CondPageBreak(TITULO_SIN_HUERFANO), Paragraph(en_linea(linea[4:]), E["h2"])]
            i += 1
        elif linea.startswith("#### "):
            historia.append(Paragraph(en_linea(linea[5:]), E["h3"]))
            i += 1
        elif linea.strip() == "<!-- salto -->":
            historia.append(PageBreak())
            i += 1
        elif linea.startswith("```"):
            codigo = []
            i += 1
            while i < len(lineas) and not lineas[i].startswith("```"):
                codigo.append(lineas[i].rstrip())
                i += 1
            i += 1  # cierre ```
            # XPreformatted no corta las líneas largas y se saldrían de la hoja.
            # Courier mide 0.6 em por carácter: las que no caben se cortan en un
            # espacio y siguen abajo con 4 espacios más de sangría.
            est = E["codigo"]
            maximo = int((ancho_vertical - est.leftIndent - est.rightIndent) / (0.6 * est.fontSize))
            cortadas = []
            for l in codigo:
                if len(l) <= maximo:
                    cortadas.append(l)
                else:
                    sangria = " " * (len(l) - len(l.lstrip()) + 4)
                    cortadas += CortadorDeCodigo(maximo, subsequent_indent=sangria,
                                                 break_on_hyphens=False).wrap(l)
            texto_codigo = "\n".join(cortadas).replace("&", "&amp;").replace("<", "&lt;").replace(">", "&gt;")
            # Un bloque de código no se parte entre dos hojas (todos son cortos).
            # El renglón que lo presenta ("...:", también en una lista) y los
            # títulos de antes van en la misma hoja que el bloque.
            previos = []
            if historia and isinstance(historia[-1], Paragraph) and \
                    historia[-1].getPlainText().rstrip().endswith(":"):
                previos.insert(0, historia.pop())
                while historia and isinstance(historia[-1], Paragraph) and historia[-1].getKeepWithNext():
                    previos.insert(0, historia.pop())
            historia.append(KeepTogether(previos + [XPreformatted(texto_codigo, E["codigo"])]))
        elif IMAGEN.match(linea):
            bloques = []
            while i < len(lineas) and IMAGEN.match(lineas[i].strip()):
                pie, archivo = IMAGEN.match(lineas[i].strip()).groups()
                bloques.append((archivo, pie))
                i += 1
            if en_diagramas:
                historia += figuras(bloques, ancho_horizontal, alto_horizontal)
            else:
                historia += imagenes(bloques, ancho_vertical)
        elif linea.startswith("|"):
            filas = []
            while i < len(lineas) and lineas[i].startswith("|"):
                filas.append(celdas(lineas[i]))
                i += 1
            elementos = tabla(filas, ancho_vertical)
            # Un título (o un "...:") justo antes de la tabla pide ir con ella
            # (keepWithNext) y ReportLab lo uniría con la tabla completa: si no
            # cabe entera, se iría toda a la hoja siguiente y dejaría media hoja
            # vacía. Aquí sólo se pide que quepan los títulos, el encabezado y la
            # primera fila; la tabla se parte y repeatRows repite el encabezado.
            previos = []
            while historia and isinstance(historia[-1], Paragraph) and historia[-1].getKeepWithNext():
                previos.insert(0, historia.pop())
            if previos:
                alto = elementos[0].alto_inicio + sum(
                    p.wrap(ancho_vertical, 10000)[1] + p.getSpaceBefore() + p.getSpaceAfter()
                    for p in previos)
                previos[-1].keepWithNext = 0
                historia += [CondPageBreak(alto)] + previos
            historia += elementos
        elif en_diagramas and linea.startswith("- "):
            bloques = []
            while i < len(lineas) and lineas[i].startswith("- "):
                archivo = re.search(r"`(.+?\.png)`", lineas[i]).group(1)
                bloques.append((archivo, FIGURAS[archivo]))
                i += 1
            historia += figuras(bloques, ancho_horizontal, alto_horizontal)
        elif linea.startswith("- "):
            historia.append(Paragraph(en_linea(linea[2:]), E["li"], bulletText="•"))
            i += 1
        elif re.match(r"\d+\. ", linea):
            numero, texto = linea.split(" ", 1)
            historia.append(Paragraph(en_linea(texto), E["li"], bulletText=numero))
            i += 1
        elif linea.startswith(">"):
            # Cita: las líneas seguidas con ">" forman un párrafo en recuadro;
            # una línea ">" vacía empieza otro párrafo dentro de la misma cita.
            parrafos, actual = [], []
            while i < len(lineas) and lineas[i].startswith(">"):
                texto = lineas[i][1:].strip()
                if texto:
                    actual.append(texto)
                elif actual:
                    parrafos.append(actual)
                    actual = []
                i += 1
            if actual:
                parrafos.append(actual)
            # KeepTogether: un recuadro no se parte entre dos hojas. El párrafo
            # anterior, si pide ir con lo que sigue (p. ej. "Se dice:"), va
            # dentro del primero: keepWithNext no se une a un KeepTogether.
            cajas = [Paragraph(en_linea(" ".join(p)), E["cita"]) for p in parrafos]
            previo = []
            if historia and isinstance(historia[-1], Paragraph) and historia[-1].getKeepWithNext():
                previo = [historia.pop()]
            historia += [KeepTogether(previo + cajas[:1])]
            historia += [KeepTogether([caja]) for caja in cajas[1:]]
        else:
            parrafo = [linea]
            i += 1
            while i < len(lineas) and lineas[i].strip() and not re.match(r"(#|\||- |\d+\. |```|!\[|<!--|>)", lineas[i]):
                parrafo.append(lineas[i].rstrip())
                i += 1
            p = Paragraph(en_linea(" ".join(parrafo)), E["p"])
            # No separar "...:" (o "**...:**") de lo que sigue.
            p.keepWithNext = parrafo[-1].rstrip("*").endswith(":")
            historia.append(p)
    return historia


def pie_de_pagina(canvas, doc):
    canvas.saveState()
    canvas.setFont("Helvetica", 8)
    canvas.setFillColor(GRIS)
    ancho = canvas._pagesize[0]
    canvas.drawString(2 * cm, 1.2 * cm, PIE)
    canvas.drawRightString(ancho - 2 * cm, 1.2 * cm, str(doc.page))
    canvas.restoreState()


class Documento(BaseDocTemplate):
    """Avisa al índice (si el documento tiene uno) de cada título de sección (##)."""

    def afterFlowable(self, flowable):
        if isinstance(flowable, Paragraph) and flowable.style.name == "h1":
            self.notify("TOCEntry", (0, flowable.getPlainText(), self.page))


def indice():
    """Página "Contenido" con las secciones (##) y su número de página."""
    toc = TableOfContents(dotsMinLevel=0)
    toc.levelStyles = [E["indice"]]
    return [Paragraph("Contenido", E["indice_titulo"]), toc, PageBreak()]


def main():
    global PIE
    texto = ENTRADA.read_text(encoding="utf-8")
    lineas = texto.splitlines()
    corte = next(i for i, l in enumerate(lineas) if l.startswith("## "))
    datos = leer_encabezado(lineas[:corte])
    PIE = f"{datos['titulo']} · {datos['subtitulo']}"
    # La marca <!-- indice --> en el encabezado agrega el índice tras la portada.
    con_indice = any(l.strip() == "<!-- indice -->" for l in lineas[:corte])

    vertical, horizontal = letter, landscape(letter)
    margen_v, margen_h = 2.2 * cm, 2 * cm
    marco_v = Frame(margen_v, margen_v, vertical[0] - 2 * margen_v, vertical[1] - 2 * margen_v, id="v")
    marco_h = Frame(margen_h, margen_h, horizontal[0] - 2 * margen_h, horizontal[1] - 2 * margen_h, id="h")

    doc = Documento(
        str(SALIDA), pagesize=vertical,
        title=f"{datos['titulo']} · {datos['subtitulo']}",
        author=datos["equipo"],
        subject="Proyecto Final de Programación de Dispositivos Móviles",
        creator="docs/proyecto_final/generar_pdf.py",
    )
    doc.addPageTemplates([
        PageTemplate("portada", [marco_v], pagesize=vertical),
        PageTemplate("vertical", [marco_v], onPage=pie_de_pagina, pagesize=vertical),
        PageTemplate("horizontal", [marco_h], onPage=pie_de_pagina, pagesize=horizontal),
    ])

    # Los anchos útiles descuentan el relleno de 6 pt que ReportLab deja en cada marco.
    historia = portada(datos) + (indice() if con_indice else []) + cuerpo(
        lineas[corte:],
        ancho_vertical=vertical[0] - 2 * margen_v - 12,
        ancho_horizontal=horizontal[0] - 2 * margen_h - 12,
        alto_horizontal=horizontal[1] - 2 * margen_h - 12,
    )
    if con_indice:
        doc.multiBuild(historia)  # una pasada más para saber las páginas del índice
    else:
        doc.build(historia)
    print(f"PDF generado: {SALIDA.name}")


if __name__ == "__main__":
    main()
