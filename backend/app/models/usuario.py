"""ORM model for the usuario table."""

from datetime import datetime

from sqlalchemy import Boolean, CheckConstraint, DateTime, Integer, String, Text, func
from sqlalchemy.orm import Mapped, mapped_column, relationship

from app.db.postgres import Base


class Usuario(Base):
    """User account table (CONDUCTOR or TALLER) sharded by region_id."""

    __tablename__ = "usuario"
    __table_args__ = (
        CheckConstraint("rol IN ('CONDUCTOR', 'TALLER')", name="ck_usuario_rol"),
    )

    id_usuario: Mapped[int] = mapped_column(Integer, primary_key=True, autoincrement=True)
    nombre: Mapped[str] = mapped_column(String(120), nullable=False)
    email: Mapped[str] = mapped_column(String(150), nullable=False, unique=True)
    password_hash: Mapped[str] = mapped_column(Text, nullable=False)
    rol: Mapped[str] = mapped_column(String(20), nullable=False)
    region_id: Mapped[int] = mapped_column(Integer, nullable=False, index=True)
    email_verificado: Mapped[bool] = mapped_column(Boolean, nullable=False, default=False)
    fecha_registro: Mapped[datetime] = mapped_column(
        DateTime, nullable=False, server_default=func.current_timestamp()
    )

    vehiculos = relationship("Vehiculo", back_populates="propietario", cascade="all, delete-orphan")
    talleres = relationship("Taller", back_populates="usuario", cascade="all, delete-orphan")
    verification_tokens = relationship(
        "EmailVerificationToken", back_populates="usuario", cascade="all, delete-orphan"
    )
