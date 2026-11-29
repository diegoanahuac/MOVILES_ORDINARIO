"""Reglas de negocio de los usuarios (alias)."""

from sqlalchemy import func, select
from sqlalchemy.exc import IntegrityError
from sqlalchemy.orm import Session

from app.models import Usuario


def buscar_por_alias(db: Session, alias: str) -> Usuario | None:
    """RN09: el alias es único sin distinguir mayúsculas."""
    consulta = select(Usuario).where(func.lower(Usuario.alias) == alias.lower())
    return db.scalar(consulta)


def registrar_o_recuperar(db: Session, alias: str) -> tuple[Usuario, bool]:
    """Devuelve (usuario, creado).

    No hay contraseñas: si el alias ya existe se devuelve el mismo registro.
    Así, si el usuario reinstala la app y escribe su alias, recupera su id.
    """
    existente = buscar_por_alias(db, alias)
    if existente is not None:
        return existente, False

    usuario = Usuario(alias=alias)
    db.add(usuario)
    try:
        db.commit()
    except IntegrityError:
        # Dos registros del mismo alias llegaron al mismo tiempo y el otro se
        # guardó primero (índice único sobre lower(alias)): se devuelve ese.
        db.rollback()
        existente = buscar_por_alias(db, alias)
        if existente is None:
            raise  # fue otra restricción; la maneja app/errores.py
        return existente, False
    db.refresh(usuario)  # trae el id y creado_en que puso PostgreSQL
    return usuario, True
