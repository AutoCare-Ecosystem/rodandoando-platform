"""ORM model for the vehiculo table."""

from sqlalchemy import Boolean, CheckConstraint, ForeignKey, Integer, SmallInteger, String
from sqlalchemy.orm import Mapped, mapped_column, relationship

from app.db.postgres import Base


class Vehiculo(Base):
    """Vehicle registered by a conductor."""

    __tablename__ = "vehiculo"
    __table_args__ = (
        CheckConstraint("anio >= 1950 AND anio <= 2030", name="ck_vehiculo_anio"),
        CheckConstraint("kilometraje_actual >= 0", name="ck_vehiculo_km"),
    )

    id_vehiculo: Mapped[int] = mapped_column(Integer, primary_key=True, autoincrement=True)
    id_usuario: Mapped[int] = mapped_column(
        Integer, ForeignKey("usuario.id_usuario", ondelete="CASCADE"), nullable=False, index=True
    )
    vin: Mapped[str] = mapped_column(String(17), nullable=False, unique=True)
    marca: Mapped[str] = mapped_column(String(60), nullable=False)
    modelo: Mapped[str] = mapped_column(String(60), nullable=False)
    anio: Mapped[int] = mapped_column(SmallInteger, nullable=False)
    apodo: Mapped[str | None] = mapped_column(String(80), nullable=True)
    carroceria: Mapped[str | None] = mapped_column(String(30), nullable=True)
    color_hex: Mapped[str | None] = mapped_column(String(12), nullable=True)
    kilometraje_actual: Mapped[int] = mapped_column(Integer, nullable=False, default=0)
    region_id: Mapped[int] = mapped_column(Integer, nullable=False, index=True)
    activo: Mapped[bool] = mapped_column(
        Boolean, nullable=False, default=True, server_default="true", index=True
    )

    propietario = relationship("Usuario", back_populates="vehiculos")
    bitacoras = relationship("BitacoraPersonal", back_populates="vehiculo", cascade="all, delete-orphan")
    servicios = relationship("ServicioTaller", back_populates="vehiculo", cascade="all, delete-orphan")
