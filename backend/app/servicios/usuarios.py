"""Reglas de negocio de los usuarios: registrar o recuperar un alias único (RN09)."""

from sqlalchemy import func, select
from sqlalchemy.exc import IntegrityError
from sqlalchemy.orm import Session

from app.models import Usuario


def buscar_por_alias(db: Session, alias: str) -> Usuario | None:
    consulta = select(Usuario).where(func.lower(Usuario.alias) == alias.lower())
    return db.scalar(consulta)


def registrar_o_recuperar(db: Session, alias: str) -> tuple[Usuario, bool]:
    existente = buscar_por_alias(db, alias)
    if existente is not None:
        return existente, False

    usuario = Usuario(alias=alias)
    db.add(usuario)
    try:
        db.commit()
    except IntegrityError:
        db.rollback()
        existente = buscar_por_alias(db, alias)
        if existente is None:
            raise
        return existente, False
    db.refresh(usuario)
    return usuario, True
