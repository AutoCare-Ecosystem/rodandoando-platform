"""Exportación e importación segura de registros JSON/CSV con Pandas."""

import csv
import json
from pathlib import Path
from typing import Any

import pandas as pd

from app.core.exceptions import DataExportImportError
from app.core.interfaces import AbstractDataExporter


def clean_records(records: list[dict[str, Any]]) -> list[dict[str, Any]]:
    """Limpiar duplicados, nulos y tipos antes de persistir o exportar."""
    if not records:
        return []
    frame = pd.DataFrame(records).drop_duplicates()
    if "fecha" in frame.columns:
        frame["fecha"] = pd.to_datetime(frame["fecha"], errors="coerce")
    if "monto" in frame.columns:
        frame["monto"] = pd.to_numeric(frame["monto"], errors="coerce").fillna(0.0)
    if "kilometraje" in frame.columns:
        frame["kilometraje"] = pd.to_numeric(
            frame["kilometraje"], errors="coerce"
        ).fillna(0).astype(int)
    frame = frame.dropna(how="all")
    return frame.to_dict(orient="records")


class JsonDataExporter(AbstractDataExporter):
    def export(self, records: list[dict[str, Any]], destination: Path) -> Path:
        destination.parent.mkdir(parents=True, exist_ok=True)
        try:
            cleaned = clean_records(records)
            with destination.open("w", encoding="utf-8") as file:
                json.dump(cleaned, file, ensure_ascii=False, indent=2, default=str)
        except (OSError, TypeError, ValueError) as exc:
            raise DataExportImportError(f"No fue posible exportar JSON: {exc}") from exc
        else:
            return destination
        finally:
            pass

    def import_records(self, source: Path) -> list[dict[str, Any]]:
        try:
            with source.open("r", encoding="utf-8") as file:
                records = json.load(file)
            if not isinstance(records, list):
                raise ValueError("El JSON debe contener una lista de objetos")
        except (OSError, json.JSONDecodeError, TypeError, ValueError) as exc:
            raise DataExportImportError(f"No fue posible importar JSON: {exc}") from exc
        else:
            return clean_records(records)
        finally:
            pass


class CsvDataExporter(AbstractDataExporter):
    def export(self, records: list[dict[str, Any]], destination: Path) -> Path:
        cleaned = clean_records(records)
        destination.parent.mkdir(parents=True, exist_ok=True)
        try:
            fieldnames = list(cleaned[0].keys()) if cleaned else [
                "fecha", "categoria", "monto", "kilometraje", "id_vehiculo", "region_id"
            ]
            with destination.open("w", encoding="utf-8", newline="") as file:
                writer = csv.DictWriter(file, fieldnames=fieldnames)
                writer.writeheader()
                writer.writerows(cleaned)
        except (OSError, csv.Error, TypeError, ValueError) as exc:
            raise DataExportImportError(f"No fue posible exportar CSV: {exc}") from exc
        else:
            return destination
        finally:
            pass

    def import_records(self, source: Path) -> list[dict[str, Any]]:
        try:
            with source.open("r", encoding="utf-8", newline="") as file:
                records = list(csv.DictReader(file))
        except (OSError, csv.Error, TypeError, ValueError) as exc:
            raise DataExportImportError(f"No fue posible importar CSV: {exc}") from exc
        else:
            return clean_records(records)
        finally:
            pass
