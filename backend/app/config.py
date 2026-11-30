"""Configuración del servicio (base de datos, carpeta y límites de fotos), editable con variables de entorno."""

from pathlib import Path

from pydantic_settings import BaseSettings, SettingsConfigDict

CARPETA_BACKEND = Path(__file__).resolve().parent.parent

VERSION_API = "1.0"


class Configuracion(BaseSettings):
    model_config = SettingsConfigDict(
        env_file=CARPETA_BACKEND / ".env",
        env_file_encoding="utf-8",
        extra="ignore",
    )

    DATABASE_URL: str = "postgresql+psycopg://postgres@/huellas_db?host=/tmp&port=5433"

    CARPETA_FOTOS: Path = CARPETA_BACKEND / "uploads"

    TAMANO_MAX_FOTO: int = 2 * 1024 * 1024
    LADO_MAX_FOTO: int = 800


configuracion = Configuracion()
