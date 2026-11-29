"""POST /huellas/{id}/foto (RN12) y GET /fotos/{archivo}."""

import os
import threading
from collections.abc import Callable
from io import BytesIO
from pathlib import Path

import pytest
from ayudantes import imagen_en_bytes
from fastapi.testclient import TestClient
from PIL import Image, ImageOps
from sqlalchemy import text
from sqlalchemy.exc import OperationalError
from sqlalchemy.orm import Session

from app.database import engine
from app.main import app

DOS_MB = 2 * 1024 * 1024


def subir(cliente: TestClient, huella_id: int, contenido: bytes, nombre: str = "foto.jpg", **params: object):
    archivos = {"archivo": (nombre, contenido, "application/octet-stream")}
    return cliente.post(f"/huellas/{huella_id}/foto", files=archivos, params=params)


def filas_de_fotos() -> list[tuple]:
    with engine.connect() as conexion:
        return list(conexion.execute(text("SELECT huella_id, ruta, ancho, alto, bytes FROM fotos")))


@pytest.fixture
def huella(crear_huella: Callable[..., dict]) -> dict:
    return crear_huella()


# ----------------------------------------------------------------------------
# Subida correcta
# ----------------------------------------------------------------------------
def test_sube_jpeg_y_devuelve_huella_con_foto_url(
    cliente: TestClient, huella: dict, carpeta_fotos: Path
) -> None:
    respuesta = subir(cliente, huella["id"], imagen_en_bytes("JPEG", (400, 300)))

    assert respuesta.status_code == 201
    nombre = f"{huella['uuid_cliente']}.jpg"
    assert respuesta.json()["foto_url"] == f"http://testserver/fotos/{nombre}"
    assert (carpeta_fotos / nombre).is_file()
    assert filas_de_fotos() == [(huella["id"], nombre, 400, 300, (carpeta_fotos / nombre).stat().st_size)]


def test_rn12_reduce_a_800_px_de_lado_mayor(cliente: TestClient, huella: dict, carpeta_fotos: Path) -> None:
    subir(cliente, huella["id"], imagen_en_bytes("JPEG", (2000, 1500)))

    with Image.open(carpeta_fotos / f"{huella['uuid_cliente']}.jpg") as guardada:
        assert guardada.size == (800, 600)  # conserva la proporción 4:3
    assert filas_de_fotos()[0][2:4] == (800, 600)


def test_rn12_foto_vertical_se_reduce_por_el_alto(cliente: TestClient, huella: dict, carpeta_fotos: Path) -> None:
    subir(cliente, huella["id"], imagen_en_bytes("JPEG", (900, 1600)))

    with Image.open(carpeta_fotos / f"{huella['uuid_cliente']}.jpg") as guardada:
        assert guardada.size == (450, 800)


def test_foto_pequena_no_se_agranda(cliente: TestClient, huella: dict, carpeta_fotos: Path) -> None:
    subir(cliente, huella["id"], imagen_en_bytes("JPEG", (320, 240)))

    with Image.open(carpeta_fotos / f"{huella['uuid_cliente']}.jpg") as guardada:
        assert guardada.size == (320, 240)


def test_png_con_transparencia_se_guarda_como_jpeg(
    cliente: TestClient, huella: dict, carpeta_fotos: Path
) -> None:
    respuesta = subir(cliente, huella["id"], imagen_en_bytes("PNG", (500, 500), modo="RGBA"), "foto.png")

    assert respuesta.status_code == 201
    with Image.open(carpeta_fotos / f"{huella['uuid_cliente']}.jpg") as guardada:
        assert guardada.format == "JPEG"
        assert guardada.mode == "RGB"


def test_quita_los_metadatos_gps_de_la_foto(cliente: TestClient, huella: dict, carpeta_fotos: Path) -> None:
    exif = Image.Exif()
    exif[0x8825] = {1: "N", 2: (20.0, 58.0, 1.234), 3: "W", 4: (89.0, 37.0, 25.678)}  # GPSInfo
    exif[0x010F] = "Apple"  # marca de la cámara
    contenido = imagen_en_bytes("JPEG", (400, 300), exif=exif.tobytes())

    subir(cliente, huella["id"], contenido)

    with Image.open(carpeta_fotos / f"{huella['uuid_cliente']}.jpg") as guardada:
        assert len(guardada.getexif()) == 0


def test_respeta_la_orientacion_del_iphone(cliente: TestClient, huella: dict, carpeta_fotos: Path) -> None:
    exif = Image.Exif()
    exif[0x0112] = 6  # Orientación: girar 90° (así guarda el iPhone las fotos verticales)
    contenido = imagen_en_bytes("JPEG", (400, 300), exif=exif.tobytes())

    subir(cliente, huella["id"], contenido)

    with Image.open(carpeta_fotos / f"{huella['uuid_cliente']}.jpg") as guardada:
        assert guardada.size == (300, 400)


def test_reemplaza_la_foto_anterior(cliente: TestClient, huella: dict, carpeta_fotos: Path) -> None:
    subir(cliente, huella["id"], imagen_en_bytes("JPEG", (400, 300)))

    respuesta = subir(cliente, huella["id"], imagen_en_bytes("PNG", (200, 100)), "otra.png")

    assert respuesta.status_code == 201
    filas = filas_de_fotos()
    assert len(filas) == 1  # una sola fila por huella
    assert filas[0][2:4] == (200, 100)
    assert [archivo.name for archivo in carpeta_fotos.iterdir()] == [f"{huella['uuid_cliente']}.jpg"]


def test_nunca_usa_el_nombre_que_manda_el_cliente(
    cliente: TestClient, huella: dict, carpeta_fotos: Path
) -> None:
    respuesta = subir(cliente, huella["id"], imagen_en_bytes(), nombre="../../malicioso.jpg")

    assert respuesta.status_code == 201
    assert respuesta.json()["foto_url"].endswith(f"/fotos/{huella['uuid_cliente']}.jpg")
    assert not (carpeta_fotos.parent.parent / "malicioso.jpg").exists()
    assert [archivo.name for archivo in carpeta_fotos.iterdir()] == [f"{huella['uuid_cliente']}.jpg"]


def test_jpeg_multi_imagen_mpo_se_acepta(cliente: TestClient, huella: dict, carpeta_fotos: Path) -> None:
    # Pillow llama "MPO" a los JPEG con varias imágenes (algunos iPhone y cámaras).
    salida = BytesIO()
    Image.new("RGB", (640, 480), "red").save(
        salida, "MPO", save_all=True, append_images=[Image.new("RGB", (640, 480), "blue")]
    )

    respuesta = subir(cliente, huella["id"], salida.getvalue())

    assert respuesta.status_code == 201
    with Image.open(carpeta_fotos / f"{huella['uuid_cliente']}.jpg") as guardada:
        assert guardada.format == "JPEG"
        assert guardada.size == (640, 480)


def test_exif_danado_no_impide_guardar_la_foto(
    cliente: TestClient, huella: dict, carpeta_fotos: Path, monkeypatch: pytest.MonkeyPatch
) -> None:
    # Con un EXIF mal formado, Pillow puede lanzar TypeError o struct.error al
    # aplicar la orientación. Antes eso respondía 500; ahora la foto se guarda sin girar.
    def exif_danado(imagen: Image.Image) -> Image.Image:
        raise TypeError("write_string() takes 2 positional arguments")

    monkeypatch.setattr(ImageOps, "exif_transpose", exif_danado)

    respuesta = subir(cliente, huella["id"], imagen_en_bytes("JPEG", (400, 300)))

    assert respuesta.status_code == 201
    with Image.open(carpeta_fotos / f"{huella['uuid_cliente']}.jpg") as guardada:
        assert guardada.size == (400, 300)


def test_rn12_foto_de_exactamente_2_mb_se_acepta(cliente: TestClient, huella: dict) -> None:
    jpeg = imagen_en_bytes("JPEG", (400, 300))
    contenido = jpeg + b"\0" * (DOS_MB - len(jpeg))  # relleno después del JPEG
    assert len(contenido) == DOS_MB

    respuesta = subir(cliente, huella["id"], contenido)

    assert respuesta.status_code == 201


def test_foto_url_usa_el_host_de_la_peticion(cliente: TestClient, huella: dict) -> None:
    # El iPhone por Wi-Fi llega con la IP de la Mac: la URL de la foto debe usarla.
    host = {"host": "192.168.1.50:8000"}
    archivos = {"archivo": ("foto.jpg", imagen_en_bytes(), "image/jpeg")}

    subida = cliente.post(f"/huellas/{huella['id']}/foto", files=archivos, headers=host)
    detalle = cliente.get(f"/huellas/{huella['id']}", headers=host)

    esperado = f"http://192.168.1.50:8000/fotos/{huella['uuid_cliente']}.jpg"
    assert subida.json()["foto_url"] == esperado
    assert detalle.json()["foto_url"] == esperado


def test_el_autor_puede_indicar_su_usuario_id(cliente: TestClient, huella: dict, usuario_id: int) -> None:
    respuesta = subir(cliente, huella["id"], imagen_en_bytes(), usuario_id=usuario_id)

    assert respuesta.status_code == 201


def test_la_foto_aparece_en_detalle_y_lista(cliente: TestClient, huella: dict) -> None:
    subida = subir(cliente, huella["id"], imagen_en_bytes()).json()

    detalle = cliente.get(f"/huellas/{huella['id']}").json()
    lista = cliente.get("/huellas").json()["huellas"]

    assert detalle["foto_url"] == subida["foto_url"]
    assert lista[0]["foto_url"] == subida["foto_url"]


# ----------------------------------------------------------------------------
# Errores al subir
# ----------------------------------------------------------------------------
def test_huella_inexistente_devuelve_404(cliente: TestClient) -> None:
    respuesta = subir(cliente, 999, imagen_en_bytes())

    assert respuesta.status_code == 404
    assert respuesta.json() == {"detalle": "No existe la huella 999"}


def test_otro_usuario_no_puede_subir_la_foto(
    cliente: TestClient, huella: dict, crear_usuario: Callable[[str], int]
) -> None:
    intruso = crear_usuario("intruso")

    respuesta = subir(cliente, huella["id"], imagen_en_bytes(), usuario_id=intruso)

    assert respuesta.status_code == 403
    assert respuesta.json() == {"detalle": "Sólo el autor puede subir la foto de esta huella"}


def test_rn12_foto_de_mas_de_2_mb_devuelve_413(cliente: TestClient, huella: dict, carpeta_fotos: Path) -> None:
    contenido = b"\xff\xd8\xff" + os.urandom(DOS_MB)  # 2 MB + 3 bytes

    respuesta = subir(cliente, huella["id"], contenido)

    assert respuesta.status_code == 413
    assert respuesta.json() == {"detalle": "La foto no puede pesar más de 2 MB"}
    assert filas_de_fotos() == []


def test_rn12_png_valido_de_mas_de_2_mb_devuelve_413(cliente: TestClient, huella: dict) -> None:
    ruido = Image.frombytes("RGB", (1000, 1000), os.urandom(1000 * 1000 * 3))
    salida = BytesIO()
    ruido.save(salida, "PNG")
    assert len(salida.getvalue()) > DOS_MB

    respuesta = subir(cliente, huella["id"], salida.getvalue(), "ruido.png")

    assert respuesta.status_code == 413


@pytest.mark.parametrize(
    ("contenido", "nombre"),
    [
        (b"esto no es una imagen", "foto.jpg"),
        (imagen_en_bytes("GIF", (50, 50), modo="RGB"), "animacion.gif"),
        (imagen_en_bytes("BMP", (50, 50)), "foto.bmp"),
        (imagen_en_bytes("JPEG", (400, 300))[:300], "cortada.jpg"),  # JPEG incompleto
    ],
)
def test_formato_no_permitido_devuelve_415(
    cliente: TestClient, huella: dict, contenido: bytes, nombre: str
) -> None:
    respuesta = subir(cliente, huella["id"], contenido, nombre)

    assert respuesta.status_code == 415
    assert respuesta.json()["detalle"] in (
        "La foto debe ser JPEG o PNG",
        "No se pudo leer la imagen; envía una foto JPEG o PNG",
    )
    assert filas_de_fotos() == []


@pytest.mark.parametrize("lado", [8000, 14000])
def test_png_con_demasiados_pixeles_devuelve_413(cliente: TestClient, huella: dict, lado: int) -> None:
    # Pesan unos KB pero ocuparían cientos de MB al abrirlos. 8000x8000 pasa del
    # límite propio (PIXELES_MAX) y 14000x14000 del de Pillow: los dos son 413.
    salida = BytesIO()
    Image.new("1", (lado, lado)).save(salida, "PNG")

    respuesta = subir(cliente, huella["id"], salida.getvalue(), "enorme.png")

    assert respuesta.status_code == 413
    assert respuesta.json() == {"detalle": "La foto tiene demasiados píxeles"}


def commit_que_falla(self: Session) -> None:
    raise OperationalError("COMMIT", {}, Exception("se cayó la base"))


def test_si_falla_la_base_no_queda_foto_huerfana(
    cliente: TestClient, huella: dict, carpeta_fotos: Path, monkeypatch: pytest.MonkeyPatch
) -> None:
    monkeypatch.setattr(Session, "commit", commit_que_falla)

    respuesta = subir(cliente, huella["id"], imagen_en_bytes())

    assert respuesta.status_code == 503
    assert list(carpeta_fotos.iterdir()) == []  # ni la foto ni el temporal
    monkeypatch.undo()
    assert cliente.get(f"/fotos/{huella['uuid_cliente']}.jpg").status_code == 404


def test_si_falla_la_base_la_foto_anterior_queda_intacta(
    cliente: TestClient, huella: dict, carpeta_fotos: Path, monkeypatch: pytest.MonkeyPatch
) -> None:
    subir(cliente, huella["id"], imagen_en_bytes("JPEG", (400, 300)))
    archivo = carpeta_fotos / f"{huella['uuid_cliente']}.jpg"
    antes = archivo.read_bytes()
    monkeypatch.setattr(Session, "commit", commit_que_falla)

    respuesta = subir(cliente, huella["id"], imagen_en_bytes("PNG", (800, 400)), "otra.png")

    assert respuesta.status_code == 503
    assert archivo.read_bytes() == antes
    assert [a.name for a in carpeta_fotos.iterdir()] == [archivo.name]
    assert filas_de_fotos() == [(huella["id"], archivo.name, 400, 300, len(antes))]


def test_si_falla_el_disco_no_queda_temporal(
    huella: dict, carpeta_fotos: Path, monkeypatch: pytest.MonkeyPatch
) -> None:
    def disco_lleno(ruta: Path, datos: bytes) -> None:
        with open(ruta, "wb") as archivo:
            archivo.write(datos[:10])  # alcanza a escribir un poco y falla
        raise OSError(28, "No space left on device")

    monkeypatch.setattr(Path, "write_bytes", disco_lleno)

    with TestClient(app, raise_server_exceptions=False) as cliente:
        respuesta = subir(cliente, huella["id"], imagen_en_bytes())

    assert respuesta.status_code == 500
    assert respuesta.json() == {"detalle": "Ocurrió un error interno en el servidor"}
    assert list(carpeta_fotos.iterdir()) == []
    assert filas_de_fotos() == []


def foto_con_ruido() -> bytes:
    """JPEG de 1600x1200 con ruido: tarda unos 30 ms en procesarse, lo suficiente
    para que varias subidas simultáneas se encimen de verdad."""
    salida = BytesIO()
    Image.effect_noise((1600, 1200), 60).convert("RGB").save(salida, "JPEG", quality=90)
    return salida.getvalue()


def al_mismo_tiempo(tareas: list[Callable[[], int]]) -> list[int]:
    """Ejecuta las tareas en hilos que arrancan a la vez y devuelve sus resultados."""
    barrera = threading.Barrier(len(tareas))
    resultados: list[int] = []

    def correr(tarea: Callable[[], int]) -> None:
        barrera.wait()
        resultados.append(tarea())

    hilos = [threading.Thread(target=correr, args=(tarea,)) for tarea in tareas]
    for hilo in hilos:
        hilo.start()
    for hilo in hilos:
        hilo.join()
    return resultados


def test_subidas_simultaneas_de_la_misma_huella(cliente: TestClient, huella: dict, carpeta_fotos: Path) -> None:
    # Antes: dos filas de fotos para la misma huella (409) y temporales pisados (500).
    contenido = foto_con_ruido()

    codigos = al_mismo_tiempo([lambda: subir(cliente, huella["id"], contenido).status_code] * 6)

    assert codigos == [201] * 6
    archivo = carpeta_fotos / f"{huella['uuid_cliente']}.jpg"
    assert [a.name for a in carpeta_fotos.iterdir()] == [archivo.name]  # sin temporales
    assert filas_de_fotos() == [(huella["id"], archivo.name, 800, 600, archivo.stat().st_size)]


def test_subidas_simultaneas_de_huellas_distintas(
    cliente: TestClient, crear_huella: Callable[..., dict], carpeta_fotos: Path
) -> None:
    # Cada subida usa su propio archivo temporal: ninguna pisa el de otra.
    huellas = [crear_huella() for _ in range(6)]
    contenido = foto_con_ruido()

    codigos = al_mismo_tiempo([lambda h=h: subir(cliente, h["id"], contenido).status_code for h in huellas])

    assert codigos == [201] * 6
    nombres = sorted(f"{h['uuid_cliente']}.jpg" for h in huellas)
    assert sorted(a.name for a in carpeta_fotos.iterdir()) == nombres
    for _, ruta, ancho, alto, bytes_ in filas_de_fotos():
        assert (ancho, alto, bytes_) == (800, 600, (carpeta_fotos / ruta).stat().st_size)


def test_sin_archivo_devuelve_422(cliente: TestClient, huella: dict) -> None:
    respuesta = cliente.post(f"/huellas/{huella['id']}/foto")

    assert respuesta.status_code == 422
    assert respuesta.json()["errores"] == [{"campo": "archivo", "mensaje": "es obligatorio"}]


# ----------------------------------------------------------------------------
# GET /fotos/{archivo}
# ----------------------------------------------------------------------------
def test_descarga_la_foto_como_jpeg(cliente: TestClient, huella: dict, carpeta_fotos: Path) -> None:
    foto_url = subir(cliente, huella["id"], imagen_en_bytes()).json()["foto_url"]

    respuesta = cliente.get(foto_url)

    assert respuesta.status_code == 200
    assert respuesta.headers["content-type"] == "image/jpeg"
    assert respuesta.content == (carpeta_fotos / f"{huella['uuid_cliente']}.jpg").read_bytes()


def test_foto_inexistente_devuelve_404(cliente: TestClient) -> None:
    nombre = "123e4567-e89b-12d3-a456-426614174000.jpg"

    respuesta = cliente.get(f"/fotos/{nombre}")

    assert respuesta.status_code == 404
    assert respuesta.json() == {"detalle": f"No existe la foto {nombre}"}


@pytest.mark.parametrize(
    "ruta",
    [
        "/fotos/..%2Fapp%2Fconfig.py",
        "/fotos/%2E%2E%2F%2E%2E%2Fetc%2Fpasswd",
        "/fotos/%2E%2E",
        "/fotos/conftest.py",
        "/fotos/123E4567-E89B-12D3-A456-426614174000.JPG",
        "/fotos/123e4567-e89b-12d3-a456-426614174000.jpg.tmp",
    ],
)
def test_protege_contra_path_traversal(cliente: TestClient, carpeta_fotos: Path, ruta: str) -> None:
    # Un archivo real fuera de la carpeta de fotos, al que se intenta llegar.
    (carpeta_fotos.parent / "secreto.txt").write_text("no deberías verme")

    respuesta = cliente.get(ruta)

    assert respuesta.status_code == 404
    assert "no deberías verme" not in respuesta.text
    assert "detalle" in respuesta.json()


@pytest.mark.parametrize(
    "nombre",
    [
        "notas.txt",
        "123e4567-e89b-12d3-a456-426614174000.jpg.tmp",
        "123E4567-E89B-12D3-A456-426614174000.jpg",  # el UUID siempre va en minúsculas
        "123e4567-e89b-12d3-a456-426614174000.png",
    ],
)
def test_solo_sirve_archivos_con_nombre_uuid_jpg(cliente: TestClient, carpeta_fotos: Path, nombre: str) -> None:
    # El archivo SÍ existe dentro de la carpeta de fotos: si se sirve o no depende
    # sólo de que el nombre cumpla el patrón <uuid>.jpg (PATRON_NOMBRE_FOTO).
    (carpeta_fotos / nombre).write_text("secreto")

    respuesta = cliente.get(f"/fotos/{nombre}")

    assert respuesta.status_code == 404
    assert respuesta.json() == {"detalle": f"No existe la foto {nombre}"}


def test_borrar_la_huella_borra_el_archivo_y_la_fila(
    cliente: TestClient, huella: dict, usuario_id: int, carpeta_fotos: Path
) -> None:
    foto_url = subir(cliente, huella["id"], imagen_en_bytes()).json()["foto_url"]

    respuesta = cliente.delete(f"/huellas/{huella['id']}", params={"usuario_id": usuario_id})

    assert respuesta.status_code == 204
    assert list(carpeta_fotos.iterdir()) == []
    assert filas_de_fotos() == []
    assert cliente.get(foto_url).status_code == 404
