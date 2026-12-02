"""ORM model for the servicio_taller table."""

from datetime import datetime
from decimal import Decimal

from sqlalchemy import (
    CheckConstraint,
    DateTime,
    ForeignKey,
    Integer,
    Numeric,
    String,
    Text,
    func,
)
from sqlalchemy.orm import Mapped, mapped_column, relationship

from app.db.postgres import Base


class ServicioTaller(Base):
    """Certified workshop service order with SHA-256 integrity hash."""

    __tablename__ = "servicio_taller"
    __table_args__ = (
        CheckConstraint("kilometraje >= 0", name="ck_servicio_km"),
        CheckConstraint("costo_total >= 0", name="ck_servicio_costo"),
        CheckConstraint(
            "estatus IN ('PENDIENTE', 'EN_PROCESO', 'FINALIZADO')",
            name="ck_servicio_estatus",
        ),
    )

    id_servicio: Mapped[int] = mapped_column(Integer, primary_key=True, autoincrement=True)
    id_vehiculo: Mapped[int] = mapped_column(
        Integer, ForeignKey("vehiculo.id_vehiculo", ondelete="CASCADE"), nullable=False, index=True
    )
    id_taller: Mapped[int] = mapped_column(
        Integer, ForeignKey("taller.id_taller", ondelete="RESTRICT"), nullable=False, index=True
    )
    fecha: Mapped[datetime] = mapped_column(
        DateTime, nullable=False, server_default=func.current_timestamp()
    )
    kilometraje: Mapped[int] = mapped_column(Integer, nullable=False)
    tipo_servicio: Mapped[str] = mapped_column(String(100), nullable=False)
    costo_total: Mapped[Decimal] = mapped_column(Numeric(10, 2), nullable=False)
    diagnostico_tecnico: Mapped[str | None] = mapped_column(Text, nullable=True)
    estatus: Mapped[str] = mapped_column(String(20), nullable=False, default="PENDIENTE")
    hash_integridad: Mapped[str] = mapped_column(String(64), nullable=False)
    region_id: Mapped[int] = mapped_column(Integer, nullable=False, index=True)

    vehiculo = relationship("Vehiculo", back_populates="servicios")
    taller = relationship("Taller", back_populates="servicios")
