"""Conexión con PostgreSQL usando SQLAlchemy 2."""

from collections.abc import Iterator
from typing import Annotated

from fastapi import Depends
from sqlalchemy import create_engine
from sqlalchemy.orm import DeclarativeBase, Session, sessionmaker

from app.config import configuracion

# El engine administra un grupo (pool) de conexiones reutilizables.
# - pool_pre_ping revisa que la conexión siga viva antes de usarla; así, si
#   PostgreSQL se reinició, no falla la primera petición.
# - connect_timeout corta en 3 s si la base no responde, y statement_timeout
#   cancela cualquier consulta que tarde más de 5 s (p. ej. si otra sesión de
#   psql o pgAdmin dejó una tabla bloqueada). La app espera 10 s como máximo
#   (RNF04) y debe recibir un 503 con mensaje, no quedarse colgada.
engine = create_engine(
    configuracion.DATABASE_URL,
    pool_pre_ping=True,
    connect_args={"connect_timeout": 3, "options": "-c statement_timeout=5000"},
)

# Fábrica de sesiones: cada petición HTTP usa su propia sesión.
SessionLocal = sessionmaker(bind=engine, autoflush=False)


class Base(DeclarativeBase):
    """Clase base de los modelos (tablas) de SQLAlchemy."""


def get_db() -> Iterator[Session]:
    """Dependencia de FastAPI: abre una sesión y la cierra al terminar la petición."""
    with SessionLocal() as sesion:
        yield sesion


# Atajo para declarar la sesión en los endpoints: `db: SesionBD`.
SesionBD = Annotated[Session, Depends(get_db)]
