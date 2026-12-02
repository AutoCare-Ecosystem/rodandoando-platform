"""ORM model for the taller table."""

from decimal import Decimal

from sqlalchemy import ForeignKey, Integer, Numeric, String, Text
from sqlalchemy.orm import Mapped, mapped_column, relationship

from app.db.postgres import Base


class Taller(Base):
    """Mechanical workshop profile associated with a TALLER user."""

    __tablename__ = "taller"

    id_taller: Mapped[int] = mapped_column(Integer, primary_key=True, autoincrement=True)
    id_usuario: Mapped[int] = mapped_column(
        Integer, ForeignKey("usuario.id_usuario", ondelete="CASCADE"), nullable=False
    )
    nombre: Mapped[str] = mapped_column(String(120), nullable=False)
    direccion: Mapped[str] = mapped_column(Text, nullable=False)
    latitud: Mapped[Decimal] = mapped_column(Numeric(9, 6), nullable=False)
    longitud: Mapped[Decimal] = mapped_column(Numeric(9, 6), nullable=False)
    region_id: Mapped[int] = mapped_column(Integer, nullable=False, index=True)
    telefono: Mapped[str | None] = mapped_column(String(20), nullable=True)

    usuario = relationship("Usuario", back_populates="talleres")
    servicios = relationship("ServicioTaller", back_populates="taller")
