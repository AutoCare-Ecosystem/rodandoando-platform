"""Async SQLAlchemy engines and shard routing for PostgreSQL Norte/Sur."""

from collections.abc import AsyncGenerator, Callable
from contextlib import AbstractAsyncContextManager

from sqlalchemy import text
from sqlalchemy.exc import SQLAlchemyError
from sqlalchemy.ext.asyncio import (
    AsyncEngine,
    AsyncSession,
    async_sessionmaker,
    create_async_engine,
)
from sqlalchemy.orm import DeclarativeBase

from app.core.config import get_settings


class Base(DeclarativeBase):
    """Declarative base for all SQLAlchemy ORM models."""


def _build_engine(url: str, ssl_mode: str) -> AsyncEngine:
    connect_args: dict[str, object] = {}
    if url.startswith("postgresql+asyncpg://") and ssl_mode == "require":
        connect_args["ssl"] = "require"
    return create_async_engine(
        url,
        echo=False,
        pool_pre_ping=True,
        connect_args=connect_args,
    )


_engines: dict[str, AsyncEngine] = {}
_sessionmakers: dict[str, async_sessionmaker[AsyncSession]] = {}


def get_shard_key(region_id: int, read_only: bool = False) -> str:
    """Resolve logical shard name from region_id (1=Norte, 2=Sur)."""
    if region_id == 1:
        settings = get_settings()
        return "replica" if (read_only and settings.use_read_replica) else "norte"
    if region_id == 2:
        return "sur"
    raise ValueError(f"region_id inválido: {region_id}. Debe ser 1 (Norte) o 2 (Sur).")


def get_engine(shard_key: str) -> AsyncEngine:
    """Lazily create and return an AsyncEngine for the requested shard."""
    if shard_key not in _engines:
        settings = get_settings()
        url_map = {
            "norte": settings.db_norte_url,
            "sur": settings.db_sur_url,
            "replica": settings.db_replica_url,
        }
        if shard_key not in url_map:
            raise ValueError(f"Shard desconocido: {shard_key}")
        _engines[shard_key] = _build_engine(url_map[shard_key], settings.db_ssl_mode)
    return _engines[shard_key]


def get_sessionmaker(shard_key: str) -> async_sessionmaker[AsyncSession]:
    """Return an async sessionmaker bound to the requested regional shard."""
    if shard_key not in _sessionmakers:
        engine = get_engine(shard_key)
        _sessionmakers[shard_key] = async_sessionmaker(
            bind=engine,
            class_=AsyncSession,
            expire_on_commit=False,
        )
    return _sessionmakers[shard_key]


ShardSessionFactory = Callable[[int, bool], AbstractAsyncContextManager[AsyncSession]]


def get_shard_session_factory() -> ShardSessionFactory:
    """Dependency returning a callable that opens an AsyncSession for a region_id."""

    def _open_session(
        region_id: int, read_only: bool = False
    ) -> AbstractAsyncContextManager[AsyncSession]:
        shard_key = get_shard_key(region_id=region_id, read_only=read_only)
        return get_sessionmaker(shard_key)()

    return _open_session


async def get_db_session(
    region_id: int = 1, read_only: bool = False
) -> AsyncGenerator[AsyncSession, None]:
    """FastAPI dependency yielding an AsyncSession for the target region shard."""
    shard_key = get_shard_key(region_id=region_id, read_only=read_only)
    session_factory = get_sessionmaker(shard_key)
    async with session_factory() as session:
        yield session


async def ensure_runtime_columns() -> None:
    """Apply lightweight idempotent column additions on active PostgreSQL shards."""
    for shard_key in ("norte", "sur"):
        try:
            engine = get_engine(shard_key)
            if engine.dialect.name != "postgresql":
                continue
            async with engine.begin() as conn:
                for ddl in (
                    "ALTER TABLE vehiculo ADD COLUMN IF NOT EXISTS activo BOOLEAN NOT NULL DEFAULT TRUE",
                    "ALTER TABLE vehiculo ADD COLUMN IF NOT EXISTS carroceria VARCHAR(30)",
                    "ALTER TABLE vehiculo ADD COLUMN IF NOT EXISTS color_hex VARCHAR(12)",
                ):
                    await conn.execute(text(ddl))
        except (SQLAlchemyError, OSError, ValueError):
            # Ignore when DB is offline or running isolated unit tests.
            continue
        else:
            continue
        finally:
            pass


async def close_all_engines() -> None:
    """Dispose all cached SQLAlchemy async engines on shutdown."""
    for engine in _engines.values():
        await engine.dispose()
    _engines.clear()
    _sessionmakers.clear()
