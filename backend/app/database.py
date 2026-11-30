"""Conexión con PostgreSQL usando SQLAlchemy 2: engine, sesiones y dependencia get_db de FastAPI."""

from collections.abc import Iterator
from typing import Annotated

from fastapi import Depends
from sqlalchemy import create_engine
from sqlalchemy.orm import DeclarativeBase, Session, sessionmaker

from app.config import configuracion

engine = create_engine(
    configuracion.DATABASE_URL,
    pool_pre_ping=True,
    connect_args={"connect_timeout": 3, "options": "-c statement_timeout=5000"},
)

SessionLocal = sessionmaker(bind=engine, autoflush=False)


class Base(DeclarativeBase):
    pass


def get_db() -> Iterator[Session]:
    with SessionLocal() as sesion:
        yield sesion


SesionBD = Annotated[Session, Depends(get_db)]
