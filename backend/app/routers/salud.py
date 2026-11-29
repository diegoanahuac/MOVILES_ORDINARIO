"""GET /salud: la app lo usa en Ajustes para "Probar conexión"."""

from fastapi import APIRouter
from sqlalchemy import text

from app.config import VERSION_API
from app.database import SesionBD
from app.errores import ServicioNoDisponible
from app.schemas import ErrorRespuesta, Salud

router = APIRouter(tags=["Salud"])


@router.get(
    "/salud",
    response_model=Salud,
    response_description="El servicio y la base de datos responden",
    summary="Probar la conexión",
    description=(
        "Confirma que el servicio está encendido, que la base de datos responde y "
        "que ya tiene sus tablas. Si no, devuelve 503 con el detalle del problema."
    ),
    responses={503: {"model": ErrorRespuesta, "description": "La base de datos no responde o le faltan las tablas"}},
)
def revisar_salud(db: SesionBD) -> Salud:
    # Si la base no responde, SQLAlchemy lanza OperationalError y el manejador
    # de app/errores.py contesta 503. to_regclass devuelve NULL si la tabla no
    # existe: así se detecta una base a la que no se le aplicó sql/schema.sql.
    tablas_listas = db.scalar(
        text(
            "SELECT to_regclass('usuarios') IS NOT NULL"
            " AND to_regclass('huellas') IS NOT NULL"
            " AND to_regclass('fotos') IS NOT NULL"
        )
    )
    if not tablas_listas:
        raise ServicioNoDisponible("La base de datos no tiene las tablas: ejecuta sql/schema.sql")
    return Salud(estado="ok", base_de_datos="ok", version=VERSION_API)
