"""Reglas de negocio de las huellas compartidas."""

import uuid

from sqlalchemy import func, select
from sqlalchemy.exc import IntegrityError
from sqlalchemy.orm import Session, joinedload

from app.config import configuracion
from app.errores import Conflicto, NoEncontrado, SinPermiso
from app.models import Huella, Usuario
from app.schemas import HuellaEntrada


def obtener_huella(db: Session, huella_id: int, bloquear: bool = False) -> Huella:
    """Busca la huella o lanza NoEncontrado.

    Con bloquear=True usa SELECT ... FOR UPDATE: la fila queda reservada hasta el
    commit y otra petición que quiera bloquearla espera su turno.
    """
    huella = db.get(Huella, huella_id, with_for_update=bloquear)
    if huella is None:
        raise NoEncontrado(f"No existe la huella {huella_id}")
    return huella


def buscar_por_uuid(db: Session, uuid_cliente: uuid.UUID) -> Huella | None:
    return db.scalar(select(Huella).where(Huella.uuid_cliente == uuid_cliente))


def revisar_reenvio(existente: Huella, usuario_id: int) -> Huella:
    """RN13: un reenvío del mismo autor devuelve la huella; de otro autor es un conflicto."""
    if existente.usuario_id != usuario_id:
        raise Conflicto("Ese identificador (UUID) ya pertenece a una huella de otro usuario")
    return existente


def registrar_huella(db: Session, datos: HuellaEntrada) -> tuple[Huella, bool]:
    """Devuelve (huella, creada).

    Las reglas que dependen sólo de los datos (RN01, RN02, RN03, RN05) ya las
    revisó HuellaEntrada; aquí van las que necesitan consultar la base.
    """
    if db.get(Usuario, datos.usuario_id) is None:
        raise NoEncontrado(f"No existe el usuario {datos.usuario_id}")

    # RN13: si el teléfono reenvía la misma entrada (mismo UUID), por ejemplo
    # porque se cortó la conexión antes de recibir la respuesta, se devuelve la
    # huella que ya existía en lugar de crear un duplicado.
    existente = buscar_por_uuid(db, datos.uuid_cliente)
    if existente is not None:
        return revisar_reenvio(existente, datos.usuario_id), False

    huella = Huella(**datos.model_dump())
    db.add(huella)
    try:
        db.commit()
    except IntegrityError:
        # Dos envíos del mismo UUID llegaron al mismo tiempo (p. ej. el reintento
        # automático y el botón Reintentar) y el otro se guardó primero: el UNIQUE
        # de uuid_cliente rechazó este. Se trata igual que un reenvío (RN13).
        db.rollback()
        existente = buscar_por_uuid(db, datos.uuid_cliente)
        if existente is None:
            raise  # fue otra restricción; la maneja app/errores.py
        return revisar_reenvio(existente, datos.usuario_id), False
    db.refresh(huella)  # trae el id y creado_en que puso PostgreSQL
    return huella, True


def listar_huellas(
    db: Session,
    limite: int,
    desplazamiento: int,
    animo: str | None = None,
    usuario_id: int | None = None,
) -> tuple[int, list[Huella]]:
    """Devuelve (total, página de huellas), de la más reciente a la más antigua."""
    filtros = []
    if animo is not None:
        filtros.append(Huella.animo == animo)
    if usuario_id is not None:
        filtros.append(Huella.usuario_id == usuario_id)

    total = db.scalar(select(func.count()).select_from(Huella).where(*filtros))

    consulta = (
        select(Huella)
        .where(*filtros)
        # joinedload trae el autor y la foto en la misma consulta (un JOIN),
        # en vez de hacer una consulta extra por cada huella.
        .options(joinedload(Huella.usuario), joinedload(Huella.foto))
        # El id desempata huellas con la misma fecha para que el orden sea
        # siempre el mismo y la paginación no repita ni salte huellas.
        .order_by(Huella.fecha.desc(), Huella.id.desc())
        .limit(limite)
        .offset(desplazamiento)
    )
    return total or 0, list(db.scalars(consulta))


def eliminar_huella(db: Session, huella_id: int, usuario_id: int) -> None:
    # bloquear: si justo se está subiendo su foto, espera a que termine para
    # saber qué archivo borrar.
    huella = obtener_huella(db, huella_id, bloquear=True)
    # RN08: sólo el autor (mismo alias, es decir, mismo usuario_id) puede borrarla.
    if huella.usuario_id != usuario_id:
        raise SinPermiso("Sólo el autor puede borrar esta huella")

    nombre_foto = huella.foto.ruta if huella.foto is not None else None
    db.delete(huella)  # PostgreSQL borra también la fila de la foto (ON DELETE CASCADE)
    db.commit()

    # El archivo se borra después del commit: si la base fallara, la foto seguiría ahí.
    if nombre_foto is not None:
        (configuracion.CARPETA_FOTOS / nombre_foto).unlink(missing_ok=True)
