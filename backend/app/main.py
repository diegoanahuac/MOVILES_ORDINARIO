"""Punto de entrada del servicio web de Huellas.

Arranque (desde backend/):  ./run.sh
Documentación interactiva:   http://127.0.0.1:8000/docs
"""

from collections.abc import AsyncIterator
from contextlib import asynccontextmanager

from fastapi import FastAPI
from fastapi.responses import RedirectResponse

from app.config import VERSION_API, configuracion
from app.errores import registrar_manejadores
from app.routers import fotos, huellas, salud, usuarios

DESCRIPCION = """
Servicio web de **Huellas 2.0**, el diario personal con foto, voz y ubicación.

La app guarda todo el diario en el teléfono; sólo las entradas con
**"Compartir esta huella"** activo llegan aquí (RN04). Este servicio las guarda en
PostgreSQL y las ofrece a la pantalla **Explorar**.

Flujo para compartir:

1. `POST /usuarios` con el alias, una sola vez (devuelve el `id` del usuario).
2. `POST /huellas` con los datos de la entrada y su `uuid_cliente`.
3. `POST /huellas/{huella_id}/foto` con la imagen.

Todas las respuestas de error son JSON con un campo `detalle` en español.
"""

ETIQUETAS = [
    {"name": "Salud", "description": "Prueba de conexión desde Ajustes."},
    {"name": "Usuarios", "description": "Registro y recuperación del alias (no hay contraseñas)."},
    {"name": "Huellas", "description": "Registrar, consultar y borrar huellas compartidas."},
    {"name": "Fotos", "description": "Subir y descargar las fotos de las huellas."},
]


@asynccontextmanager
async def ciclo_de_vida(app: FastAPI) -> AsyncIterator[None]:
    # Al arrancar: se asegura de que exista la carpeta de las fotos.
    configuracion.CARPETA_FOTOS.mkdir(parents=True, exist_ok=True)
    yield


app = FastAPI(
    title="Huellas API",
    version=VERSION_API,
    description=DESCRIPCION,
    openapi_tags=ETIQUETAS,
    lifespan=ciclo_de_vida,
)

registrar_manejadores(app)
app.include_router(salud.router)
app.include_router(usuarios.router)
app.include_router(huellas.router)
app.include_router(fotos.router)


@app.get("/", include_in_schema=False)
def inicio() -> RedirectResponse:
    """Abrir la raíz en el navegador lleva directo a la documentación."""
    return RedirectResponse(url="/docs")
