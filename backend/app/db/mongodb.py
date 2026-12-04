"""Async MongoDB client for analytical logs and metrics."""

import os

from motor.motor_asyncio import (
    AsyncIOMotorClient,
    AsyncIOMotorCollection,
    AsyncIOMotorDatabase,
)

from app.core.config import get_settings

_mongo_client: AsyncIOMotorClient | None = None


def get_mongo_client() -> AsyncIOMotorClient:
    """Return singleton Motor client connected to MongoDB analytics node."""
    global _mongo_client
    if _mongo_client is None:
        settings = get_settings()
        kwargs: dict[str, object] = {}
        if "tls=true" in settings.mongo_url and os.path.exists("/certs/ca.crt"):
            kwargs["tlsCAFile"] = "/certs/ca.crt"
        _mongo_client = AsyncIOMotorClient(settings.mongo_url, **kwargs)
    return _mongo_client


def get_mongo_database() -> AsyncIOMotorDatabase:
    """Return the analytical MongoDB database."""
    settings = get_settings()
    return get_mongo_client()[settings.mongo_db_name]


def get_analytics_collection() -> AsyncIOMotorCollection:
    """Return the logs_y_metricas_analiticas collection."""
    return get_mongo_database()["logs_y_metricas_analiticas"]


def close_mongo_client() -> None:
    """Close the MongoDB client connection if active."""
    global _mongo_client
    if _mongo_client is not None:
        _mongo_client.close()
        _mongo_client = None