"""ORM model for the bitacora_personal table."""

from datetime import date
from decimal import Decimal

from sqlalchemy import (
    CheckConstraint,
    Date,
    ForeignKey,
    Integer,
    Numeric,
    String,
    Text,
    func,
)
from sqlalchemy.orm import Mapped, mapped_column, relationship

from app.db.postgres import Base


class BitacoraPersonal(Base):
    """Personal vehicle expense and fuel log."""

    __tablename__ = "bitacora_personal"
    __table_args__ = (
        CheckConstraint("kilometraje >= 0", name="ck_bitacora_km"),
        CheckConstraint(
            "categoria IN ('GASOLINA', 'REFACCION', 'MANTENIMIENTO_PROPIO', 'SEGURO')",
            name="ck_bitacora_categoria",
        ),
        CheckConstraint("monto > 0", name="ck_bitacora_monto"),
    )

    id_registro: Mapped[int] = mapped_column(Integer, primary_key=True, autoincrement=True)
    id_vehiculo: Mapped[int] = mapped_column(
        Integer, ForeignKey("vehiculo.id_vehiculo", ondelete="CASCADE"), nullable=False, index=True
    )
    fecha: Mapped[date] = mapped_column(Date, nullable=False, server_default=func.current_date())
    kilometraje: Mapped[int] = mapped_column(Integer, nullable=False)
    categoria: Mapped[str] = mapped_column(String(30), nullable=False)
    monto: Mapped[Decimal] = mapped_column(Numeric(10, 2), nullable=False)
    notas: Mapped[str | None] = mapped_column(Text, nullable=True)
    region_id: Mapped[int] = mapped_column(Integer, nullable=False, index=True)

    vehiculo = relationship("Vehiculo", back_populates="bitacoras")
