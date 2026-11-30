"""Modelos de SQLAlchemy: una clase por tabla de sql/schema.sql (usuarios, huellas y fotos)."""

import uuid
from datetime import datetime

from sqlalchemy import ForeignKey, Numeric, SmallInteger, String, Text, func
from sqlalchemy.orm import Mapped, mapped_column, relationship

from app.database import Base


class Usuario(Base):
    __tablename__ = "usuarios"

    id: Mapped[int] = mapped_column(primary_key=True)
    alias: Mapped[str] = mapped_column(String(20))
    creado_en: Mapped[datetime] = mapped_column(server_default=func.localtimestamp())

    huellas: Mapped[list["Huella"]] = relationship(
        back_populates="usuario", passive_deletes=True
    )


class Huella(Base):
    __tablename__ = "huellas"

    id: Mapped[int] = mapped_column(primary_key=True)
    usuario_id: Mapped[int] = mapped_column(ForeignKey("usuarios.id", ondelete="CASCADE"))
    uuid_cliente: Mapped[uuid.UUID] = mapped_column(unique=True)
    titulo: Mapped[str] = mapped_column(String(60))
    contenido: Mapped[str] = mapped_column(Text)
    fecha: Mapped[datetime]
    latitud: Mapped[float | None] = mapped_column(Numeric(6, 3, asdecimal=False))
    longitud: Mapped[float | None] = mapped_column(Numeric(7, 3, asdecimal=False))
    animo: Mapped[str] = mapped_column(String(10))
    calificacion: Mapped[int] = mapped_column(SmallInteger)
    creado_en: Mapped[datetime] = mapped_column(server_default=func.localtimestamp())

    usuario: Mapped[Usuario] = relationship(back_populates="huellas")
    foto: Mapped["Foto | None"] = relationship(
        back_populates="huella", cascade="all, delete-orphan", passive_deletes=True
    )


class Foto(Base):
    __tablename__ = "fotos"

    id: Mapped[int] = mapped_column(primary_key=True)
    huella_id: Mapped[int] = mapped_column(
        ForeignKey("huellas.id", ondelete="CASCADE"), unique=True
    )
    ruta: Mapped[str] = mapped_column(String(100))
    ancho: Mapped[int]
    alto: Mapped[int]
    bytes: Mapped[int]
    creado_en: Mapped[datetime] = mapped_column(server_default=func.localtimestamp())

    huella: Mapped[Huella] = relationship(back_populates="foto")
