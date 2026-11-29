#!/usr/bin/env python3
"""Genera un PDF con el estilo del proyecto a partir de un Markdown sencillo.

Uso, desde esta carpeta (necesita ReportLab y Graphviz):

    pip install reportlab
    for d in *.dot; do dot -Tpng -Gdpi=200 "$d" -o "${d%.dot}.png"; done
    python3 generar_pdf.py                       # REQUISITOS.md -> Huellas2_Requisitos_y_Reglas_de_Negocio.pdf
    python3 generar_pdf.py DOCUMENTACION.md Huellas2_Documentacion.pdf

La portada se arma con el encabezado del Markdown (título, profesor, equipo y
versión). Se entiende: ## y ### (títulos), párrafos, listas con "-" o "1.",
tablas con "|", bloques de código con ```, imágenes ![pie](archivo.png) (las
verticales, como capturas del teléfono, se acomodan de tres en tres) y la
marca <!-- salto --> para cambiar de página. La sección "Diagramas" se imprime
en hojas horizontales, una figura por hoja.
"""

import re
import sys
from pathlib import Path

from reportlab.lib import colors
from reportlab.lib.enums import TA_CENTER
from reportlab.lib.pagesizes import landscape, letter
from reportlab.lib.styles import ParagraphStyle
from reportlab.lib.units import cm
from reportlab.platypus import (
    BaseDocTemplate,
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

CARPETA = Path(__file__).resolve().parent
ENTRADA = CARPETA / (sys.argv[1] if len(sys.argv) > 1 else "REQUISITOS.md")
SALIDA = CARPETA / (sys.argv[2] if len(sys.argv) > 2 else "Huellas2_Requisitos_y_Reglas_de_Negocio.pdf")
PIE = "Huellas 2.0"  # se reemplaza por "título · subtítulo" al leer el encabezado
ALTO_CAPTURA = 9.2 * cm  # alto de cada captura vertical del teléfono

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
    "c_uni": estilo("c_uni", fontSize=13, leading=15, textColor=GRIS, spaceAfter=6),
    "c_materia": estilo("c_materia", fontSize=12, leading=15, spaceAfter=6),
    "c_prof": estilo("c_prof", fontSize=11, leading=15, textColor=GRIS),
    "c_titulo": estilo("c_titulo", fontName="Helvetica-Bold", fontSize=34, leading=40),
    "c_sub": estilo("c_sub", fontSize=16, leading=21, textColor=NARANJA),
    "c_fase": estilo("c_fase", fontSize=12, leading=15, textColor=GRIS, spaceBefore=6),
    "c_dato": estilo("c_dato", spaceAfter=6),
}


def en_linea(texto):
    """Convierte **negritas** y `código` de Markdown al marcado de ReportLab."""
    texto = texto.replace("&", "&amp;").replace("<", "&lt;").replace(">", "&gt;")
    texto = re.sub(r"\*\*(.+?)\*\*", r"<b>\1</b>", texto)
    return re.sub(r"`(.+?)`", r'<font face="Courier">\1</font>', texto)


def celdas(linea):
    return [c.strip() for c in linea.strip().strip("|").split("|")]


def tabla(filas, ancho_total):
    encabezado, cuerpo = filas[0], filas[2:]  # filas[1] es la línea |---|
    pesos = ANCHOS.get(tuple(encabezado), [1] * len(encabezado))
    anchos = [ancho_total * p / sum(pesos) for p in pesos]
    datos = [[Paragraph(en_linea(c), E["celda_enc"]) for c in encabezado]]
    datos += [[Paragraph(en_linea(c), E["celda"]) for c in fila] for fila in cuerpo]
    t = Table(datos, colWidths=anchos, repeatRows=1)
    t.setStyle(TableStyle([
        ("BACKGROUND", (0, 0), (-1, 0), FONDO_ENCABEZADO),
        ("VALIGN", (0, 0), (-1, -1), "TOP"),
        ("LINEBELOW", (0, 0), (-1, -1), 0.5, LINEA),
        ("BOX", (0, 0), (-1, -1), 0.5, LINEA),
        ("LEFTPADDING", (0, 0), (-1, -1), 6),
        ("RIGHTPADDING", (0, 0), (-1, -1), 6),
        ("TOPPADDING", (0, 0), (-1, -1), 4),
        ("BOTTOMPADDING", (0, 0), (-1, -1), 4),
    ]))
    return [t, Spacer(1, 8)]


def leer_encabezado(lineas):
    """Saca los datos de la portada de las líneas anteriores al primer '## '."""
    titulo, subtitulo = lineas[0].lstrip("# ").split(" · ", 1)
    meta = " ".join(l for l in lineas[1:] if l.strip())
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
        Paragraph(d["profesor"], E["c_prof"]),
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
        salida.append(KeepTogether([img, Paragraph(pie, E["pie_figura"])]))
        if i < len(bloques) - 1:
            salida.append(PageBreak())
    return salida


def imagenes(bloques, ancho):
    """Imágenes del texto: las horizontales a todo lo ancho; las verticales
    (capturas del teléfono) en filas de tres con su pie debajo."""
    salida, verticales = [], []

    def vaciar_verticales():
        for k in range(0, len(verticales), 3):
            fila = verticales[k:k + 3]
            celdas_fila = []
            for archivo, pie in fila:
                img = Image(str(ENTRADA.parent / archivo))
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
            historia.append(Paragraph(en_linea(titulo), E["h1"]))
            i += 1
        elif linea.startswith("### "):
            historia.append(Paragraph(en_linea(linea[4:]), E["h2"]))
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
            texto_codigo = "\n".join(codigo).replace("&", "&amp;").replace("<", "&lt;").replace(">", "&gt;")
            historia.append(XPreformatted(texto_codigo, E["codigo"]))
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
            historia += tabla(filas, ancho_vertical)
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
        else:
            parrafo = [linea]
            i += 1
            while i < len(lineas) and lineas[i].strip() and not re.match(r"(#|\||- |\d+\. |```|!\[|<!--)", lineas[i]):
                parrafo.append(lineas[i].rstrip())
                i += 1
            p = Paragraph(en_linea(" ".join(parrafo)), E["p"])
            p.keepWithNext = parrafo[-1].endswith(":")  # no separar "...:" de su lista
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


def main():
    global PIE
    texto = ENTRADA.read_text(encoding="utf-8")
    lineas = texto.splitlines()
    corte = next(i for i, l in enumerate(lineas) if l.startswith("## "))
    datos = leer_encabezado(lineas[:corte])
    PIE = f"{datos['titulo']} · {datos['subtitulo']}"

    vertical, horizontal = letter, landscape(letter)
    margen_v, margen_h = 2.2 * cm, 2 * cm
    marco_v = Frame(margen_v, margen_v, vertical[0] - 2 * margen_v, vertical[1] - 2 * margen_v, id="v")
    marco_h = Frame(margen_h, margen_h, horizontal[0] - 2 * margen_h, horizontal[1] - 2 * margen_h, id="h")

    doc = BaseDocTemplate(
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
    historia = portada(datos) + cuerpo(
        lineas[corte:],
        ancho_vertical=vertical[0] - 2 * margen_v - 12,
        ancho_horizontal=horizontal[0] - 2 * margen_h - 12,
        alto_horizontal=horizontal[1] - 2 * margen_h - 12,
    )
    doc.build(historia)
    print(f"PDF generado: {SALIDA.name}")


if __name__ == "__main__":
    main()
