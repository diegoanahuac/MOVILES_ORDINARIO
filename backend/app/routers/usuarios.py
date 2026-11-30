"""Endpoint POST /usuarios: registrar o recuperar un alias."""

from fastapi import APIRouter, Response, status

from app.database import SesionBD
from app.schemas import ErrorValidacion, UsuarioEntrada, UsuarioSalida
from app.servicios import usuarios as servicio

router = APIRouter(tags=["Usuarios"])


@router.post(
    "/usuarios",
    response_model=UsuarioSalida,
    status_code=status.HTTP_201_CREATED,
    response_description="Alias registrado",
    summary="Registrar o recuperar un alias",
    description=(
        "Registra un alias nuevo (201). Si el alias ya existe, sin distinguir "
        "mayúsculas, devuelve el registro que ya existía (200) para que el usuario "
        "recupere su id. El alias lleva de 3 a 20 letras, números o guion bajo (RN09)."
    ),
    responses={
        200: {"model": UsuarioSalida, "description": "El alias ya existía"},
        422: {"model": ErrorValidacion, "description": "Alias inválido (RN09)"},
    },
)
def registrar_usuario(datos: UsuarioEntrada, response: Response, db: SesionBD) -> UsuarioSalida:
    usuario, creado = servicio.registrar_o_recuperar(db, datos.alias)
    if not creado:
        response.status_code = status.HTTP_200_OK
    return UsuarioSalida.model_validate(usuario)
