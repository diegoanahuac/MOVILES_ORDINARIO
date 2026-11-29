"""Configuración del servicio.

Los valores por omisión sirven para correr todo en la Mac del equipo. Cualquiera
se puede cambiar con una variable de entorno del mismo nombre o con un archivo
backend/.env (que no se sube a git), por ejemplo:

    DATABASE_URL=postgresql+psycopg://postgres@/huellas_db?host=/tmp&port=5433
"""

from pathlib import Path

from pydantic_settings import BaseSettings, SettingsConfigDict

# Carpeta backend/ (este archivo está en backend/app/config.py).
CARPETA_BACKEND = Path(__file__).resolve().parent.parent

# Versión de la API; se muestra en /salud y en Swagger.
VERSION_API = "1.0"


class Configuracion(BaseSettings):
    model_config = SettingsConfigDict(
        env_file=CARPETA_BACKEND / ".env",
        env_file_encoding="utf-8",
        extra="ignore",
    )

    # PostgreSQL propio del proyecto: socket en /tmp, puerto 5433, sin contraseña.
    DATABASE_URL: str = "postgresql+psycopg://postgres@/huellas_db?host=/tmp&port=5433"

    # Carpeta donde se guardan los archivos JPEG de las fotos.
    CARPETA_FOTOS: Path = CARPETA_BACKEND / "uploads"

    # RN12: la foto no puede pasar de 2 MB y se reduce a 800 px de lado mayor.
    TAMANO_MAX_FOTO: int = 2 * 1024 * 1024
    LADO_MAX_FOTO: int = 800


# Instancia única que usa todo el proyecto.
configuracion = Configuracion()
