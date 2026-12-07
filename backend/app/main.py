"""FastAPI application entrypoint with security middlewares, rate limit, CORS, and OpenAPI."""

import time
from collections import defaultdict, deque
from contextlib import asynccontextmanager

from fastapi import FastAPI, Request, Response, status
from fastapi.middleware.cors import CORSMiddleware
from fastapi.responses import JSONResponse
from sqlalchemy.exc import SQLAlchemyError

from app.core.config import get_settings
from app.core.exceptions import RodandoAndoBaseError
from app.db.mongodb import close_mongo_client
from app.db.postgres import close_all_engines, ensure_runtime_columns
from app.routers import analytics, auth, bitacora, talleres, vehiculos


@asynccontextmanager
async def lifespan(_: FastAPI):
    """Manage startup and graceful shutdown of DB connection pools."""
    await ensure_runtime_columns()
    yield
    await close_all_engines()
    close_mongo_client()


def create_app() -> FastAPI:
    """Create and configure the FastAPI application instance."""
    settings = get_settings()
    app = FastAPI(
        title=settings.app_name,
        version="1.0.0",
        description=(
            "Capa intermedia REST para RodandoAndo: autenticación JWT (CONDUCTOR/TALLER), "
            "validación Pydantic v2, enrutamiento a fragmentos PostgreSQL (Norte/Sur) "
            "y analítica con MongoDB, Pandas y Matplotlib."
        ),
        docs_url="/docs",
        redoc_url="/redoc",
        openapi_url="/openapi.json",
        lifespan=lifespan,
    )

    app.add_middleware(
        CORSMiddleware,
        allow_origins=settings.cors_origins,
        allow_origin_regex=settings.cors_origin_regex,
        allow_credentials=True,
        allow_methods=["GET", "POST", "PUT", "PATCH", "DELETE", "OPTIONS"],
        allow_headers=["Authorization", "Content-Type", "Accept"],
    )

    @app.exception_handler(RodandoAndoBaseError)
    async def rodandoando_error_handler(_: Request, exc: RodandoAndoBaseError) -> JSONResponse:
        return JSONResponse(
            status_code=exc.status_code,
            content={"detail": exc.message, "code": exc.code},
        )

    request_log: dict[str, deque[float]] = defaultdict(deque)

    @app.middleware("http")
    async def security_and_rate_limit_middleware(request: Request, call_next) -> Response:
        client_ip = request.client.host if request.client else "unknown"
        now = time.monotonic()
        window = settings.rate_limit_window_seconds
        timestamps = request_log[client_ip]
        while timestamps and now - timestamps[0] > window:
            timestamps.popleft()

        if len(timestamps) >= settings.rate_limit_requests:
            return JSONResponse(
                status_code=status.HTTP_429_TOO_MANY_REQUESTS,
                content={"detail": "Límite de peticiones excedido. Intenta más tarde."},
            )
        timestamps.append(now)

        response: Response = await call_next(request)
        response.headers.setdefault("X-Content-Type-Options", "nosniff")
        response.headers.setdefault("X-Frame-Options", "DENY")
        response.headers.setdefault("Referrer-Policy", "strict-origin-when-cross-origin")
        response.headers.setdefault(
            "Strict-Transport-Security",
            "max-age=31536000; includeSubDomains",
        )
        response.headers.setdefault(
            "Permissions-Policy",
            "geolocation=(), microphone=(), camera=()",
        )
        response.headers.setdefault("Cross-Origin-Embedder-Policy", "unsafe-none")
        if request.url.path.startswith("/auth"):
            response.headers.setdefault(
                "Cache-Control",
                "no-store, no-cache, must-revalidate, private",
            )
        return response

    @app.exception_handler(SQLAlchemyError)
    @app.exception_handler(OSError)
    async def database_unavailable_handler(_: Request, __: Exception) -> JSONResponse:
        return JSONResponse(
            status_code=status.HTTP_503_SERVICE_UNAVAILABLE,
            content={
                "detail": (
                    "Base de datos no disponible. Verifica que Docker/PostgreSQL "
                    "esté iniciado y configurado en .env."
                )
            },
        )

    @app.get("/", include_in_schema=False)
    async def root_status() -> dict[str, str]:
        """Root service status endpoint."""
        return {"service": "rodandoando-api", "status": "ok"}

    @app.get("/health", tags=["Sistema"])
    async def health_check() -> dict[str, str]:
        """Container healthcheck endpoint."""
        return {
            "status": "ok",
            "service": settings.app_name,
            "docs": "/docs",
            "openapi": "/openapi.json",
        }

    app.include_router(auth.router)
    app.include_router(vehiculos.router)
    app.include_router(bitacora.router)
    app.include_router(talleres.router)
    app.include_router(analytics.router)

    return app


app = create_app()