"""Contratos abstractos para repositorios, exportadores y analítica."""

from abc import ABC, abstractmethod
from pathlib import Path
from typing import Any


class AbstractRepository(ABC):
    """Interfaz única de acceso a persistencia."""

    @abstractmethod
    async def get_by_id(self, identifier: int) -> dict[str, Any] | None:
        """Obtiene una entidad por identificador."""


class AbstractDataExporter(ABC):
    """Contrato ISP para exportadores de datos polimórficos."""

    @abstractmethod
    def export(self, records: list[dict[str, Any]], destination: Path) -> Path:
        """Exporta registros y devuelve la ruta creada."""

    @abstractmethod
    def import_records(self, source: Path) -> list[dict[str, Any]]:
        """Importa registros desde un archivo."""


class AbstractAnalyticsProcessor(ABC):
    """Contrato de un procesador analítico."""

    @abstractmethod
    def process(self, records: list[dict[str, Any]]) -> Any:
        """Procesa los registros y devuelve un resultado."""
