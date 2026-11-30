"""Reglas de negocio de las huellas: registrar sin duplicados (RN13), listar y borrar (RN08)."""

import uuid

from sqlalchemy import func, select
from sqlalchemy.exc import IntegrityError
from sqlalchemy.orm import Session, joinedload

from app.config import configuracion
from app.errores import Conflicto, NoEncontrado, SinPermiso
from app.models import Huella, Usuario
from app.schemas import HuellaEntrada


def obtener_huella(db: Session, huella_id: int, bloquear: bool = False) -> Huella:
    huella = db.get(Huella, huella_id, with_for_update=bloquear)
    if huella is None:
        raise NoEncontrado(f"No existe la huella {huella_id}")
    return huella


def buscar_por_uuid(db: Session, uuid_cliente: uuid.UUID) -> Huella | None:
    return db.scalar(select(Huella).where(Huella.uuid_cliente == uuid_cliente))


def revisar_reenvio(existente: Huella, usuario_id: int) -> Huella:
    if existente.usuario_id != usuario_id:
        raise Conflicto("Ese identificador (UUID) ya pertenece a una huella de otro usuario")
    return existente


def registrar_huella(db: Session, datos: HuellaEntrada) -> tuple[Huella, bool]:
    if db.get(Usuario, datos.usuario_id) is None:
        raise NoEncontrado(f"No existe el usuario {datos.usuario_id}")

    existente = buscar_por_uuid(db, datos.uuid_cliente)
    if existente is not None:
        return revisar_reenvio(existente, datos.usuario_id), False

    huella = Huella(**datos.model_dump())
    db.add(huella)
    try:
        db.commit()
    except IntegrityError:
        db.rollback()
        existente = buscar_por_uuid(db, datos.uuid_cliente)
        if existente is None:
            raise
        return revisar_reenvio(existente, datos.usuario_id), False
    db.refresh(huella)
    return huella, True


def listar_huellas(
    db: Session,
    limite: int,
    desplazamiento: int,
    animo: str | None = None,
    usuario_id: int | None = None,
) -> tuple[int, list[Huella]]:
    filtros = []
    if animo is not None:
        filtros.append(Huella.animo == animo)
    if usuario_id is not None:
        filtros.append(Huella.usuario_id == usuario_id)

    total = db.scalar(select(func.count()).select_from(Huella).where(*filtros))

    consulta = (
        select(Huella)
        .where(*filtros)
        .options(joinedload(Huella.usuario), joinedload(Huella.foto))
        .order_by(Huella.fecha.desc(), Huella.id.desc())
        .limit(limite)
        .offset(desplazamiento)
    )
    return total or 0, list(db.scalars(consulta))


def eliminar_huella(db: Session, huella_id: int, usuario_id: int) -> None:
    huella = obtener_huella(db, huella_id, bloquear=True)
    if huella.usuario_id != usuario_id:
        raise SinPermiso("Sólo el autor puede borrar esta huella")

    nombre_foto = huella.foto.ruta if huella.foto is not None else None
    db.delete(huella)
    db.commit()

    if nombre_foto is not None:
        (configuracion.CARPETA_FOTOS / nombre_foto).unlink(missing_ok=True)
