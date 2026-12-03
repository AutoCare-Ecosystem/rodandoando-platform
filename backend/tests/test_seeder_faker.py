"""Tests for the 100,000-record Faker synthetic data generator."""

import pytest

from app.services.seeder_faker import (
    SeederPlan,
    SyntheticDatasetGenerator,
    _seed_postgres_shard,
    run_seeder,
)


def test_seeder_plan_defaults_to_100k_records() -> None:
    """Verify default SeederPlan generates exactly 100,000 relational records."""
    plan = SeederPlan()
    assert plan.total_sql_records == 100000

    scaled = SeederPlan.from_total(100000, mongo_logs=5000)
    assert scaled.total_sql_records == 100000


@pytest.mark.asyncio
async def test_generate_100k_synthetic_records_dry_run() -> None:
    """Generate 100,000 synthetic records in memory and verify counts."""
    summary = await run_seeder(total_sql_records=100000, mongo_logs=2000, seed=42, dry_run=True)
    assert summary["total_sql_records"] == 100000
    assert summary["mongo_logs"] == 2000

    norte_total = sum(summary["regions"][1].values())
    sur_total = sum(summary["regions"][2].values())
    assert norte_total + sur_total == 100000
    assert norte_total == 50000
    assert sur_total == 50000


def test_sharding_constraints_and_monotonic_odometer() -> None:
    """Verify regional sharding isolation, unique VIN/email, and monotonic km."""
    plan = SeederPlan.from_total(total_sql_records=1000, mongo_logs=100)
    generator = SyntheticDatasetGenerator(seed=123, demo_password_hash="precomputed-hash")
    datasets = generator.generate_all(plan)

    all_emails: set[str] = set()
    all_vins: set[str] = set()

    for region_id, ds in datasets.items():
        assert all(u["region_id"] == region_id for u in ds.usuarios)
        assert all(t["region_id"] == region_id for t in ds.talleres)
        assert all(v["region_id"] == region_id for v in ds.vehiculos)
        assert all(b["region_id"] == region_id for b in ds.bitacoras)
        assert all(s["region_id"] == region_id for s in ds.servicios)
        assert all(m["region_id"] == region_id for m in ds.mongo_logs)

        for u in ds.usuarios:
            assert u["rol"] in ("CONDUCTOR", "TALLER")
            assert u["email"] not in all_emails
            all_emails.add(u["email"])

        for v in ds.vehiculos:
            assert len(v["vin"]) == 17
            assert v["vin"] not in all_vins
            all_vins.add(v["vin"])

        # Odometer must remain monotonically non-decreasing per vehicle
        vehicle_km = {v["temp_idx"]: v["kilometraje_actual"] for v in ds.vehiculos}
        for b in ds.bitacoras:
            v_idx = b["vehiculo_temp_idx"]
            assert b["kilometraje"] >= vehicle_km[v_idx]
            assert b["monto"] > 0
            vehicle_km[v_idx] = b["kilometraje"]

        for s in ds.servicios:
            v_idx = s["vehiculo_temp_idx"]
            assert s["kilometraje"] >= vehicle_km[v_idx]
            assert len(s["hash_integridad"]) == 64
            vehicle_km[v_idx] = s["kilometraje"]


@pytest.mark.asyncio
async def test_seed_postgres_shard_persists_into_sql_tables(db_session_factory) -> None:
    """Persist a scaled synthetic dataset into async SQLite and verify row counts."""
    engine = db_session_factory.kw["bind"]

    plan = SeederPlan.from_total(total_sql_records=200, mongo_logs=10)
    generator = SyntheticDatasetGenerator(seed=99, demo_password_hash="precomputed-hash")
    ds_norte = generator.generate_all(plan)[1]
    expected = (
        len(ds_norte.usuarios)
        + len(ds_norte.talleres)
        + len(ds_norte.vehiculos)
        + len(ds_norte.bitacoras)
        + len(ds_norte.servicios)
    )
    counts = await _seed_postgres_shard(engine, ds_norte, batch_size=50)
    assert sum(counts.values()) == expected
