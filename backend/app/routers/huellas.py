"""Endpoints de las huellas compartidas: registrar, consultar y borrar."""

from typing import Annotated

from fastapi import APIRouter, Query, Request, Response, status

from app.database import SesionBD
from app.schemas import (
    ID_MAXIMO,
    AnimoOpcional,
    ErrorRespuesta,
    ErrorValidacion,
    HuellaEntrada,
    HuellaSalida,
    IdHuella,
    PaginaHuellas,
)
from app.servicios import huellas as servicio

router = APIRouter(prefix="/huellas", tags=["Huellas"])

ERROR_404 = {"model": ErrorRespuesta, "description": "No existe la huella"}
ERROR_422 = {"model": ErrorValidacion, "description": "Datos inválidos"}


@router.post(
    "",
    response_model=HuellaSalida,
    status_code=status.HTTP_201_CREATED,
    response_description="Huella registrada",
    summary="Registrar una huella compartida",
    description=(
        "Registra una entrada del diario que el usuario decidió compartir (RN04). "
        "Si ya se había registrado el mismo `uuid_cliente` del mismo usuario, devuelve "
        "la huella existente con 200 y no crea un duplicado (RN13). "
        "Reglas: título de 3 a 60 caracteres y texto no vacío (RN01), calificación "
        "entera de 1 a 10 (RN02), fecha no posterior a hoy (RN03). La latitud y la "
        "longitud van juntas y el servidor las redondea a 3 decimales (RN05)."
    ),
    responses={
        200: {"model": HuellaSalida, "description": "Ya existía (mismo UUID); no se duplicó"},
        404: {"model": ErrorRespuesta, "description": "No existe el usuario"},
        409: {"model": ErrorRespuesta, "description": "El UUID pertenece a otro usuario"},
        422: ERROR_422,
    },
)
def registrar_huella(
    datos: HuellaEntrada, request: Request, response: Response, db: SesionBD
) -> HuellaSalida:
    huella, creada = servicio.registrar_huella(db, datos)
    if not creada:
        response.status_code = status.HTTP_200_OK
    return HuellaSalida.desde_modelo(huella, request)


@router.get(
    "",
    response_model=PaginaHuellas,
    response_description="Página de huellas",
    summary="Consultar huellas (Explorar)",
    description=(
        "Lista paginada de las huellas compartidas, de la más reciente a la más antigua "
        "(por fecha y luego por id). Se puede filtrar por estado de ánimo y por autor. "
        "`total` indica cuántas huellas cumplen el filtro, para saber si hay más páginas."
    ),
    responses={422: ERROR_422},
)
def listar_huellas(
    request: Request,
    db: SesionBD,
    limite: Annotated[int, Query(ge=1, le=50, description="Cuántas huellas devolver (1 a 50).")] = 20,
    desplazamiento: Annotated[
        int, Query(ge=0, le=ID_MAXIMO, description="Cuántas huellas saltar desde el inicio.")
    ] = 0,
    animo: Annotated[AnimoOpcional, Query(description="Filtra por ánimo; vacío = todos.")] = None,
    usuario_id: Annotated[
        int | None, Query(ge=1, le=ID_MAXIMO, description="Sólo las huellas de este autor.")
    ] = None,
) -> PaginaHuellas:
    total, huellas = servicio.listar_huellas(db, limite, desplazamiento, animo, usuario_id)
    return PaginaHuellas(
        total=total,
        limite=limite,
        desplazamiento=desplazamiento,
        huellas=[HuellaSalida.desde_modelo(huella, request) for huella in huellas],
    )


@router.get(
    "/{huella_id}",
    response_model=HuellaSalida,
    response_description="La huella pedida",
    summary="Detalle de una huella",
    description="Devuelve una huella con el alias de su autor y la URL de su foto.",
    responses={404: ERROR_404, 422: ERROR_422},
)
def obtener_huella(huella_id: IdHuella, request: Request, db: SesionBD) -> HuellaSalida:
    huella = servicio.obtener_huella(db, huella_id)
    return HuellaSalida.desde_modelo(huella, request)


@router.delete(
    "/{huella_id}",
    status_code=status.HTTP_204_NO_CONTENT,
    response_description="Huella borrada (sin contenido)",
    summary="Borrar una huella propia",
    description=(
        "Borra la huella, su fila de foto y el archivo de la imagen. "
        "Sólo el autor puede borrarla (RN08): si `usuario_id` no es el autor, responde 403."
    ),
    responses={
        403: {"model": ErrorRespuesta, "description": "No es el autor (RN08)"},
        404: ERROR_404,
        422: ERROR_422,
    },
)
def eliminar_huella(
    huella_id: IdHuella,
    usuario_id: Annotated[
        int, Query(ge=1, le=ID_MAXIMO, description="Id de quien pide borrar; debe ser el autor.")
    ],
    db: SesionBD,
) -> None:
    servicio.eliminar_huella(db, huella_id, usuario_id)
