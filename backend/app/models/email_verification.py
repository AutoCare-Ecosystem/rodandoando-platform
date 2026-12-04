"""ORM model for hashed single-use email verification tokens."""

from datetime import datetime

from sqlalchemy import Boolean, DateTime, ForeignKey, Integer, String
from sqlalchemy.orm import Mapped, mapped_column, relationship

from app.db.postgres import Base
from app.services.email_service import utc_now_naive


class EmailVerificationToken(Base):
    """Single-use verification token (stored strictly as SHA-256 hash)."""

    __tablename__ = "email_verification_token"

    id_token: Mapped[int] = mapped_column(Integer, primary_key=True, autoincrement=True)
    id_usuario: Mapped[int] = mapped_column(
        Integer, ForeignKey("usuario.id_usuario", ondelete="CASCADE"), nullable=False, index=True
    )
    email_objetivo: Mapped[str] = mapped_column(String(150), nullable=False, index=True)
    token_hash: Mapped[str] = mapped_column(String(64), nullable=False, unique=True, index=True)
    used: Mapped[bool] = mapped_column(Boolean, nullable=False, default=False)
    expires_at: Mapped[datetime] = mapped_column(DateTime, nullable=False)
    created_at: Mapped[datetime] = mapped_column(DateTime, nullable=False, default=utc_now_naive)
    region_id: Mapped[int] = mapped_column(Integer, nullable=False, index=True)

    usuario = relationship("Usuario", back_populates="verification_tokens")
