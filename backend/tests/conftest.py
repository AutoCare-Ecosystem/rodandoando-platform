"""Pytest fixtures providing an isolated async SQLite database and HTTPX client."""

import sys
from collections.abc import AsyncGenerator
from pathlib import Path

import pytest_asyncio
from httpx import ASGITransport, AsyncClient
from sqlalchemy.ext.asyncio import AsyncSession, async_sessionmaker, create_async_engine

# Ensure backend/ is importable when pytest runs from repository root (CI)
BACKEND_DIR = Path(__file__).resolve().parents[1]
if str(BACKEND_DIR) not in sys.path:
    sys.path.insert(0, str(BACKEND_DIR))

from app.db.postgres import Base
from app.main import create_app
from app.routers.analytics import _get_analytics_session
from app.routers.auth import _get_auth_session
from app.routers.bitacora import _get_bitacora_session
from app.routers.talleres import _get_talleres_session
from app.routers.vehiculos import _get_user_shard_session


@pytest_asyncio.fixture
async def db_session_factory():
    """Create a fresh in-memory async SQLite database per test."""
    engine = create_async_engine("sqlite+aiosqlite:///:memory:", echo=False)
    async with engine.begin() as conn:
        await conn.run_sync(Base.metadata.create_all)

    session_factory = async_sessionmaker(
        bind=engine,
        class_=AsyncSession,
        expire_on_commit=False,
    )
    try:
        yield session_factory
    finally:
        await engine.dispose()


@pytest_asyncio.fixture
async def client(db_session_factory) -> AsyncGenerator[AsyncClient, None]:
    """Return an HTTPX AsyncClient wired to the FastAPI app with test DB overrides."""
    app = create_app()

    async def _override_session() -> AsyncGenerator[AsyncSession, None]:
        async with db_session_factory() as session:
            yield session

    app.dependency_overrides[_get_auth_session] = _override_session
    app.dependency_overrides[_get_user_shard_session] = _override_session
    app.dependency_overrides[_get_bitacora_session] = _override_session
    app.dependency_overrides[_get_talleres_session] = _override_session
    app.dependency_overrides[_get_analytics_session] = _override_session

    transport = ASGITransport(app=app)
    async with AsyncClient(transport=transport, base_url="http://testserver") as async_client:
        yield async_client
