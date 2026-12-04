"""Pytest fixtures providing isolated async regional SQLite shards and HTTPX client."""

import sys
from collections.abc import AsyncGenerator
from pathlib import Path
from typing import Any

import pytest
import pytest_asyncio
from httpx import ASGITransport, AsyncClient
from sqlalchemy.ext.asyncio import AsyncSession, async_sessionmaker, create_async_engine

BACKEND_DIR = Path(__file__).resolve().parents[1]
if str(BACKEND_DIR) not in sys.path:
    sys.path.insert(0, str(BACKEND_DIR))

from app.core.config import get_settings
from app.db.mongodb import get_analytics_collection
from app.db.postgres import Base, ShardSessionFactory, get_shard_session_factory
from app.main import create_app
from app.services.email_service import resend_rate_limiter


@pytest.fixture(autouse=True)
def _reset_email_runtime_state(monkeypatch: pytest.MonkeyPatch):
    """Disable live DNS MX checks by default for offline tests and clear rate limits."""
    monkeypatch.setenv("EMAIL_CHECK_DELIVERABILITY", "false")
    get_settings.cache_clear()
    resend_rate_limiter.reset()
    yield
    get_settings.cache_clear()
    resend_rate_limiter.reset()


class _FakeMongoCursor:
    def __init__(self, docs: list[dict[str, Any]]) -> None:
        self._docs = docs

    def sort(self, field: str, direction: int) -> "_FakeMongoCursor":
        self._docs = sorted(
            self._docs,
            key=lambda d: d.get(field, ""),
            reverse=direction < 0,
        )
        return self

    def limit(self, count: int) -> "_FakeMongoCursor":
        self._docs = self._docs[:count]
        return self

    async def to_list(self, length: int) -> list[dict[str, Any]]:
        return self._docs[:length]


class _FakeMongoCollection:
    def __init__(self) -> None:
        self.documents: list[dict[str, Any]] = [
            {
                "tipo": "DIAGNOSTICO_TECNICO",
                "region_id": 1,
                "fecha_registro": "2026-11-20T10:00:00",
                "contenido_json": {"vehiculo_ref": 1, "rendimiento_kml": 14.2},
            },
            {
                "tipo": "METRICA_COMBUSTIBLE",
                "region_id": 2,
                "fecha_registro": "2026-11-21T12:00:00",
                "contenido_json": {"vehiculo_ref": 2, "rendimiento_kml": 13.5},
            },
        ]

    def find(self, query: dict[str, Any], projection: dict[str, int] | None = None) -> _FakeMongoCursor:
        del projection
        matched = [
            doc
            for doc in self.documents
            if all(doc.get(k) == v for k, v in query.items())
        ]
        return _FakeMongoCursor(matched)


@pytest_asyncio.fixture
async def regional_session_factories():
    """Create isolated in-memory async SQLite engines for region 1 (Norte) and region 2 (Sur)."""
    engine_norte = create_async_engine("sqlite+aiosqlite:///:memory:", echo=False)
    engine_sur = create_async_engine("sqlite+aiosqlite:///:memory:", echo=False)

    for engine in (engine_norte, engine_sur):
        async with engine.begin() as conn:
            await conn.run_sync(Base.metadata.create_all)

    factories = {
        1: async_sessionmaker(bind=engine_norte, class_=AsyncSession, expire_on_commit=False),
        2: async_sessionmaker(bind=engine_sur, class_=AsyncSession, expire_on_commit=False),
    }
    try:
        yield factories
    finally:
        await engine_norte.dispose()
        await engine_sur.dispose()


@pytest_asyncio.fixture
async def db_session_factory(regional_session_factories):
    """Backward-compatible fixture returning region 1 (Norte) session factory."""
    return regional_session_factories[1]


@pytest_asyncio.fixture
async def client(regional_session_factories) -> AsyncGenerator[AsyncClient, None]:
    """Return an HTTPX AsyncClient wired to the FastAPI app with regional shard overrides."""
    app = create_app()
    fake_mongo = _FakeMongoCollection()

    def _override_shard_factory() -> ShardSessionFactory:
        def _open_session(region_id: int, read_only: bool = False):
            del read_only
            return regional_session_factories[region_id]()

        return _open_session

    app.dependency_overrides[get_shard_session_factory] = _override_shard_factory
    app.dependency_overrides[get_analytics_collection] = lambda: fake_mongo

    transport = ASGITransport(app=app)
    async with AsyncClient(transport=transport, base_url="http://testserver") as async_client:
        yield async_client
