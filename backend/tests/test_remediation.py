"""Pruebas de remediación integral: excepciones, E/S, POO y sanitización MongoDB."""

from pathlib import Path

import pytest

from app.core.exceptions import (
    DataExportImportError,
    NoSQLInjectionError,
    RodandoAndoBaseError,
)
from app.core.interfaces import (
    AbstractAnalyticsProcessor,
    AbstractDataExporter,
    AbstractRepository,
)
from app.core.nosql_sanitizer import sanitize_mongo_payload
from app.services.analytics_service import PandasAnalyticsProcessor
from app.services.data_io_service import CsvDataExporter, JsonDataExporter, clean_records


def test_custom_exception_metadata() -> None:
    exc = RodandoAndoBaseError("Falla", "TEST_ERROR", 418)
    assert exc.message == "Falla"
    assert exc.code == "TEST_ERROR"
    assert exc.status_code == 418


@pytest.mark.parametrize("payload", [
    {"saldo": {"$ne": 100}},
    {"saldo": {"$gt": 100}},
    {"$where": "sleep(1000)"},
    {"nombre.detallado": "x"},
])
def test_nosql_sanitizer_rejects_dangerous_payload(payload: dict) -> None:
    with pytest.raises(NoSQLInjectionError):
        sanitize_mongo_payload(payload)


@pytest.mark.parametrize("exporter, suffix", [
    (JsonDataExporter(), ".json"),
    (CsvDataExporter(), ".csv"),
])
def test_json_csv_export_import_and_pandas_cleanup(
    tmp_path: Path,
    exporter: AbstractDataExporter,
    suffix: str,
) -> None:
    source = tmp_path / f"analytics{suffix}"
    records = [
        {"fecha": "2026-12-01", "monto": "500", "kilometraje": "1000", "categoria": "GASOLINA"},
        {"fecha": "2026-12-01", "monto": "500", "kilometraje": "1000", "categoria": "GASOLINA"},
    ]

    produced = exporter.export(records, source)
    imported = exporter.import_records(produced)

    assert produced.exists()
    assert len(imported) == 1
    assert imported[0]["monto"] == 500.0


def test_invalid_json_is_reported_as_data_error(tmp_path: Path) -> None:
    source = tmp_path / "invalid.json"
    source.write_text("{malformed", encoding="utf-8")
    with pytest.raises(DataExportImportError):
        JsonDataExporter().import_records(source)


def test_clean_records_removes_duplicates_and_normalizes_types() -> None:
    cleaned = clean_records([
        {"fecha": "2026-12-01", "monto": "250", "kilometraje": "40000"},
        {"fecha": "2026-12-01", "monto": "250", "kilometraje": "40000"},
    ])
    assert len(cleaned) == 1
    assert cleaned[0]["monto"] == 250.0


def test_exporters_are_abstract_polymorphic_and_processor_is_encapsulated() -> None:
    assert issubclass(JsonDataExporter, AbstractDataExporter)
    assert issubclass(CsvDataExporter, AbstractDataExporter)
    assert hasattr(AbstractRepository, "get_by_id")
    assert hasattr(AbstractAnalyticsProcessor, "process")

    processor = PandasAnalyticsProcessor([{
        "fecha": "2026-12-01",
        "categoria": "GASOLINA",
        "monto": 100,
        "kilometraje": 1000,
    }])
    assert len(processor.records) == 1
    summary = processor.process([])
    assert summary.total_gastado == 100.0
