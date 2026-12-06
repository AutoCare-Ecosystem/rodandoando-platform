"""Synthetic 100,000-record data generator using Faker for RodandoAndo shards and MongoDB.

Generates realistic Mexican automotive data partitioned by region_id:
  - region_id = 1 -> Aguascalientes Zona Norte (pg_nodo_norte_primary)
  - region_id = 2 -> Aguascalientes Zona Sur   (pg_nodo_sur_shard)
  - MongoDB       -> logs_y_metricas_analiticas (analytical logs & metrics)

All generated bitacora_personal and servicio_taller rows maintain strictly
non-decreasing odometer values per vehicle so PostgreSQL odometer triggers
(trg_actualizar_kilometraje_*) succeed without error during bulk seeding.
"""

from __future__ import annotations

import argparse
import asyncio
import hashlib
import logging
import random
from dataclasses import dataclass, field
from datetime import UTC, date, datetime, timedelta
from decimal import Decimal
from typing import Any

from faker import Faker
from sqlalchemy import insert
from sqlalchemy.ext.asyncio import AsyncEngine, create_async_engine

from app.core.config import get_settings
from app.core.nosql_sanitizer import sanitize_mongo_payload
from app.core.security import hash_password
from app.db.mongodb import close_mongo_client, get_analytics_collection
from app.models import BitacoraPersonal, ServicioTaller, Taller, Usuario, Vehiculo

logger = logging.getLogger(__name__)

# Valid VIN alphabet (excludes I, O, Q per ISO 3779)
_VIN_CHARS = "0123456789ABCDEFGHJKLMNPRSTUVWXYZ"

# Realistic automotive catalog for Mexico
_CATALOGO_VEHICULOS: list[tuple[str, str]] = [
    ("Nissan", "Versa"),
    ("Nissan", "Sentra"),
    ("Nissan", "NP300"),
    ("Mazda", "Mazda3"),
    ("Mazda", "CX-5"),
    ("Volkswagen", "Jetta"),
    ("Volkswagen", "Vento"),
    ("Chevrolet", "Aveo"),
    ("Chevrolet", "Onix"),
    ("Toyota", "Corolla"),
    ("Toyota", "Hilux"),
    ("Honda", "Civic"),
    ("Honda", "CR-V"),
    ("Kia", "Rio"),
    ("Hyundai", "Accent"),
    ("Mercedes-Benz", "190E 2.5-16 Evo II"),
]

_CATEGORIAS_BITACORA = (
    "GASOLINA",
    "GASOLINA",
    "GASOLINA",
    "REFACCION",
    "MANTENIMIENTO_PROPIO",
    "SEGURO",
)

_SERVICIOS_TALLER = (
    "Cambio de aceite y filtro",
    "Afinación mayor",
    "Servicio de frenos delanteros y traseros",
    "Alineación y balanceo",
    "Revisión de suspensión",
    "Cambio de banda de distribución",
    "Diagnóstico electrónico OBD-II",
    "Cambio de batería y alternador",
)

_ESTATUS_SERVICIO = ("PENDIENTE", "EN_PROCESO", "FINALIZADO", "FINALIZADO", "FINALIZADO")

# Bounding boxes for Aguascalientes Zona Norte (1) and Zona Sur (2)
_REGION_COORDS: dict[int, tuple[tuple[float, float], tuple[float, float]]] = {
    1: ((21.900000, 22.020000), (-102.350000, -102.240000)),
    2: ((21.780000, 21.895000), (-102.350000, -102.240000)),
}


@dataclass(frozen=True)
class SeederPlan:
    """Record count distribution per entity (defaults to exactly 100,000 SQL rows)."""

    usuarios: int = 5000
    talleres: int = 500
    vehiculos: int = 10000
    bitacoras: int = 60000
    servicios: int = 24500
    mongo_logs: int = 5000

    @property
    def total_sql_records(self) -> int:
        """Return total PostgreSQL rows across the 5 relational tables."""
        return (
            self.usuarios
            + self.talleres
            + self.vehiculos
            + self.bitacoras
            + self.servicios
        )

    @classmethod
    def from_total(cls, total_sql_records: int, mongo_logs: int = 5000) -> SeederPlan:
        """Scale table counts proportionally so their sum equals total_sql_records."""
        if total_sql_records < 20:
            raise ValueError("total_sql_records debe ser al menos 20.")

        # Default ratios: 5% users, 0.5% talleres, 10% vehicles, 60% bitacoras, 24.5% servicios
        usuarios = max(4, round(total_sql_records * 0.05))
        talleres = max(2, round(total_sql_records * 0.005))
        if talleres % 2 != 0:
            talleres += 1
        if usuarios <= talleres:
            usuarios = talleres + 2
        if usuarios % 2 != 0:
            usuarios += 1

        vehiculos = max(2, round(total_sql_records * 0.10))
        if vehiculos % 2 != 0:
            vehiculos += 1

        remaining = total_sql_records - (usuarios + talleres + vehiculos)
        if remaining < 2:
            raise ValueError("total_sql_records insuficiente para distribuir bitácoras y servicios.")

        bitacoras = round(remaining * (60.0 / 84.5))
        servicios = remaining - bitacoras
        return cls(
            usuarios=usuarios,
            talleres=talleres,
            vehiculos=vehiculos,
            bitacoras=bitacoras,
            servicios=servicios,
            mongo_logs=mongo_logs,
        )


@dataclass
class RegionalDataset:
    """In-memory synthetic dataset for a single regional shard (region_id 1 or 2)."""

    region_id: int
    usuarios: list[dict[str, Any]] = field(default_factory=list)
    talleres: list[dict[str, Any]] = field(default_factory=list)
    vehiculos: list[dict[str, Any]] = field(default_factory=list)
    bitacoras: list[dict[str, Any]] = field(default_factory=list)
    servicios: list[dict[str, Any]] = field(default_factory=list)
    mongo_logs: list[dict[str, Any]] = field(default_factory=list)


class SyntheticDatasetGenerator:
    """Deterministic Faker generator for RodandoAndo shards and MongoDB analytics."""

    def __init__(self, seed: int = 42, demo_password_hash: str | None = None) -> None:
        self.seed = seed
        self.rng = random.Random(seed)
        self.fake = Faker("es_MX")
        self.fake.seed_instance(seed)
        self.demo_password_hash = demo_password_hash or hash_password("RodandoAndo2026!")
        self._used_vins: set[str] = set()
        self._used_emails: set[str] = set()

    def _next_vin(self) -> str:
        while True:
            vin = "".join(self.rng.choice(_VIN_CHARS) for _ in range(17))
            if vin not in self._used_vins:
                self._used_vins.add(vin)
                return vin

    def _next_email(self, region_id: int, idx: int) -> str:
        prefix = "norte" if region_id == 1 else "sur"
        email = f"usuario.{prefix}.{idx}@rodandoando.mx"
        while email in self._used_emails:
            idx += 1
            email = f"usuario.{prefix}.{idx}@rodandoando.mx"
        self._used_emails.add(email)
        return email

    def generate_region(
        self,
        region_id: int,
        n_usuarios: int,
        n_talleres: int,
        n_vehiculos: int,
        n_bitacoras: int,
        n_servicios: int,
        n_mongo_logs: int,
    ) -> RegionalDataset:
        """Generate consistent, FK-linked synthetic rows for one regional shard."""
        if n_talleres > n_usuarios:
            raise ValueError("n_talleres no puede exceder n_usuarios.")

        ds = RegionalDataset(region_id=region_id)
        now = datetime.now(UTC).replace(tzinfo=None)
        lat_range, lon_range = _REGION_COORDS[region_id]

        # 1. Usuarios (conductores + dueños de taller)
        n_conductores = n_usuarios - n_talleres
        for i in range(n_usuarios):
            rol = "CONDUCTOR" if i < n_conductores else "TALLER"
            ds.usuarios.append(
                {
                    "temp_idx": i,
                    "nombre": self.fake.name()[:120],
                    "email": self._next_email(region_id, i + 1),
                    "password_hash": self.demo_password_hash,
                    "rol": rol,
                    "region_id": region_id,
                    "fecha_registro": now - timedelta(days=self.rng.randint(1, 730)),
                }
            )

        # 2. Talleres (asociados a usuarios con rol TALLER)
        for j in range(n_talleres):
            owner_idx = n_conductores + j
            ds.talleres.append(
                {
                    "temp_idx": j,
                    "usuario_temp_idx": owner_idx,
                    "nombre": f"Taller {self.fake.last_name()} {'Norte' if region_id == 1 else 'Sur'}"[:120],
                    "direccion": self.fake.street_address()[:200],
                    "latitud": Decimal(f"{self.rng.uniform(*lat_range):.6f}"),
                    "longitud": Decimal(f"{self.rng.uniform(*lon_range):.6f}"),
                    "region_id": region_id,
                    "telefono": f"449{self.rng.randint(1000000, 9999999)}",
                }
            )

        # 3. Vehículos (asociados a conductores)
        vehicle_odometers: list[int] = []
        for v_idx in range(n_vehiculos):
            owner_idx = v_idx % n_conductores
            marca, modelo = self.rng.choice(_CATALOGO_VEHICULOS)
            base_km = self.rng.randint(5000, 120000)
            vehicle_odometers.append(base_km)
            ds.vehiculos.append(
                {
                    "temp_idx": v_idx,
                    "usuario_temp_idx": owner_idx,
                    "vin": self._next_vin(),
                    "marca": marca,
                    "modelo": modelo,
                    "anio": self.rng.randint(1995, 2026),
                    "kilometraje_actual": base_km,
                    "region_id": region_id,
                }
            )

        # 4. Bitácoras personales (odómetro estrictamente no decreciente por vehículo)
        bitacoras_per_vehicle = [n_bitacoras // n_vehiculos] * n_vehiculos
        for k in range(n_bitacoras % n_vehiculos):
            bitacoras_per_vehicle[k] += 1

        start_date = date.today() - timedelta(days=365)
        for v_idx, count in enumerate(bitacoras_per_vehicle):
            current_km = vehicle_odometers[v_idx]
            for step in range(count):
                current_km += self.rng.randint(120, 650)
                categoria = self.rng.choice(_CATEGORIAS_BITACORA)
                if categoria == "GASOLINA":
                    monto = Decimal(f"{self.rng.uniform(450, 1650):.2f}")
                elif categoria == "SEGURO":
                    monto = Decimal(f"{self.rng.uniform(3500, 12500):.2f}")
                else:
                    monto = Decimal(f"{self.rng.uniform(300, 3200):.2f}")

                day_offset = int((step / max(count, 1)) * 340) + self.rng.randint(0, 15)
                ds.bitacoras.append(
                    {
                        "vehiculo_temp_idx": v_idx,
                        "fecha": min(start_date + timedelta(days=day_offset), date.today()),
                        "kilometraje": current_km,
                        "categoria": categoria,
                        "monto": monto,
                        "notas": f"Registro sintético {categoria.lower()} - {self.fake.word()}",
                        "region_id": region_id,
                    }
                )
            vehicle_odometers[v_idx] = current_km

        # 5. Servicios de taller (odómetro continúa creciendo después de bitácoras)
        servicios_per_vehicle = [n_servicios // n_vehiculos] * n_vehiculos
        for k in range(n_servicios % n_vehiculos):
            servicios_per_vehicle[k] += 1

        for v_idx, count in enumerate(servicios_per_vehicle):
            current_km = vehicle_odometers[v_idx]
            for step in range(count):
                current_km += self.rng.randint(500, 3500)
                taller_idx = self.rng.randrange(n_talleres)
                tipo_servicio = self.rng.choice(_SERVICIOS_TALLER)
                costo_total = Decimal(f"{self.rng.uniform(650, 8500):.2f}")
                diagnostico = f"Inspección completa: {tipo_servicio.lower()} en parámetro óptimo."
                estatus = self.rng.choice(_ESTATUS_SERVICIO)
                payload = f"{v_idx}|{taller_idx}|{costo_total}|{diagnostico}"
                hash_integridad = hashlib.sha256(payload.encode("utf-8")).hexdigest()
                fecha_srv = now - timedelta(days=max(1, 300 - step * 35))

                ds.servicios.append(
                    {
                        "vehiculo_temp_idx": v_idx,
                        "taller_temp_idx": taller_idx,
                        "fecha": fecha_srv,
                        "kilometraje": current_km,
                        "tipo_servicio": tipo_servicio,
                        "costo_total": costo_total,
                        "diagnostico_tecnico": diagnostico,
                        "estatus": estatus,
                        "hash_integridad": hash_integridad,
                        "region_id": region_id,
                    }
                )
            vehicle_odometers[v_idx] = current_km

        # 6. Documentos analíticos MongoDB (cumplen $jsonSchema de 01_mongo_init.js)
        tipos_doc = ("DIAGNOSTICO_TECNICO", "METRICA_COMBUSTIBLE", "AUDITORIA_SERVICIO")
        for m_idx in range(n_mongo_logs):
            tipo = tipos_doc[m_idx % len(tipos_doc)]
            ds.mongo_logs.append(
                {
                    "tipo": tipo,
                    "region_id": region_id,
                    "fecha_registro": now - timedelta(hours=self.rng.randint(1, 8760)),
                    "contenido_json": {
                        "vehiculo_ref": (m_idx % max(n_vehiculos, 1)) + 1,
                        "rendimiento_kml": round(self.rng.uniform(8.5, 19.8), 2),
                        "costo_mxn": round(self.rng.uniform(450.0, 6500.0), 2),
                        "observacion": self.fake.sentence(nb_words=8),
                        "sharding_node": "norte" if region_id == 1 else "sur",
                    },
                }
            )

        return ds

    def generate_all(self, plan: SeederPlan) -> dict[int, RegionalDataset]:
        """Generate balanced datasets across region_id=1 (Norte) and region_id=2 (Sur)."""
        n_u_1 = plan.usuarios // 2
        n_u_2 = plan.usuarios - n_u_1
        n_t_1 = plan.talleres // 2
        n_t_2 = plan.talleres - n_t_1
        n_v_1 = plan.vehiculos // 2
        n_v_2 = plan.vehiculos - n_v_1
        n_b_1 = plan.bitacoras // 2
        n_b_2 = plan.bitacoras - n_b_1
        n_s_1 = plan.servicios // 2
        n_s_2 = plan.servicios - n_s_1
        n_m_1 = plan.mongo_logs // 2
        n_m_2 = plan.mongo_logs - n_m_1

        return {
            1: self.generate_region(1, n_u_1, n_t_1, n_v_1, n_b_1, n_s_1, n_m_1),
            2: self.generate_region(2, n_u_2, n_t_2, n_v_2, n_b_2, n_s_2, n_m_2),
        }


async def _insert_batches(
    engine: AsyncEngine,
    model: type[Any],
    rows: list[dict[str, Any]],
    batch_size: int = 2000,
    returning_col: Any = None,
) -> list[int]:
    ids: list[int] = []
    if not rows:
        return ids
    stmt = insert(model).returning(returning_col) if returning_col is not None else insert(model)
    async with engine.begin() as conn:
        for i in range(0, len(rows), batch_size):
            chunk = rows[i : i + batch_size]
            result = await conn.execute(stmt, chunk)
            if returning_col is not None:
                ids.extend(int(row_id) for row_id in result.scalars().all())
    return ids


async def _seed_postgres_shard(
    engine: AsyncEngine, ds: RegionalDataset, batch_size: int = 2000
) -> dict[str, int]:
    """Insert a RegionalDataset into its corresponding PostgreSQL shard."""
    usuario_rows = [
        {
            "nombre": u["nombre"],
            "email": u["email"],
            "password_hash": u["password_hash"],
            "rol": u["rol"],
            "region_id": u["region_id"],
            "fecha_registro": u["fecha_registro"],
        }
        for u in ds.usuarios
    ]
    usuario_ids = await _insert_batches(
        engine,
        Usuario,
        usuario_rows,
        batch_size=batch_size,
        returning_col=Usuario.id_usuario,
    )

    taller_rows = [
        {
            "id_usuario": usuario_ids[t["usuario_temp_idx"]],
            "nombre": t["nombre"],
            "direccion": t["direccion"],
            "latitud": t["latitud"],
            "longitud": t["longitud"],
            "region_id": t["region_id"],
            "telefono": t["telefono"],
        }
        for t in ds.talleres
    ]
    taller_ids = await _insert_batches(
        engine,
        Taller,
        taller_rows,
        batch_size=batch_size,
        returning_col=Taller.id_taller,
    )

    vehiculo_rows = [
        {
            "id_usuario": usuario_ids[v["usuario_temp_idx"]],
            "vin": v["vin"],
            "marca": v["marca"],
            "modelo": v["modelo"],
            "anio": v["anio"],
            "kilometraje_actual": v["kilometraje_actual"],
            "region_id": v["region_id"],
        }
        for v in ds.vehiculos
    ]
    vehiculo_ids = await _insert_batches(
        engine,
        Vehiculo,
        vehiculo_rows,
        batch_size=batch_size,
        returning_col=Vehiculo.id_vehiculo,
    )

    bitacora_rows = [
        {
            "id_vehiculo": vehiculo_ids[b["vehiculo_temp_idx"]],
            "fecha": b["fecha"],
            "kilometraje": b["kilometraje"],
            "categoria": b["categoria"],
            "monto": b["monto"],
            "notas": b["notas"],
            "region_id": b["region_id"],
        }
        for b in ds.bitacoras
    ]
    await _insert_batches(
        engine,
        BitacoraPersonal,
        bitacora_rows,
        batch_size=batch_size,
    )

    servicio_rows = [
        {
            "id_vehiculo": vehiculo_ids[s["vehiculo_temp_idx"]],
            "id_taller": taller_ids[s["taller_temp_idx"]],
            "fecha": s["fecha"],
            "kilometraje": s["kilometraje"],
            "tipo_servicio": s["tipo_servicio"],
            "costo_total": s["costo_total"],
            "diagnostico_tecnico": s["diagnostico_tecnico"],
            "estatus": s["estatus"],
            "hash_integridad": s["hash_integridad"],
            "region_id": s["region_id"],
        }
        for s in ds.servicios
    ]
    await _insert_batches(
        engine,
        ServicioTaller,
        servicio_rows,
        batch_size=batch_size,
    )

    return {
        "usuarios": len(usuario_ids),
        "talleres": len(taller_ids),
        "vehiculos": len(vehiculo_ids),
        "bitacoras": len(bitacora_rows),
        "servicios": len(servicio_rows),
    }


async def run_seeder(
    total_sql_records: int = 100000,
    mongo_logs: int = 5000,
    seed: int = 42,
    dry_run: bool = False,
) -> dict[str, Any]:
    """Generate and optionally persist 100k synthetic records into Norte, Sur, and MongoDB."""
    plan = SeederPlan.from_total(total_sql_records=total_sql_records, mongo_logs=mongo_logs)
    generator = SyntheticDatasetGenerator(seed=seed)
    datasets = generator.generate_all(plan)

    summary: dict[str, Any] = {
        "total_sql_records": plan.total_sql_records,
        "mongo_logs": plan.mongo_logs,
        "dry_run": dry_run,
        "regions": {
            1: {
                "usuarios": len(datasets[1].usuarios),
                "talleres": len(datasets[1].talleres),
                "vehiculos": len(datasets[1].vehiculos),
                "bitacoras": len(datasets[1].bitacoras),
                "servicios": len(datasets[1].servicios),
            },
            2: {
                "usuarios": len(datasets[2].usuarios),
                "talleres": len(datasets[2].talleres),
                "vehiculos": len(datasets[2].vehiculos),
                "bitacoras": len(datasets[2].bitacoras),
                "servicios": len(datasets[2].servicios),
            },
        },
    }

    if dry_run:
        return summary

    settings = get_settings()
    connect_args = {"ssl": "require"} if settings.db_ssl_mode == "require" else {}
    engine_norte = create_async_engine(settings.db_norte_url, connect_args=connect_args)
    engine_sur = create_async_engine(settings.db_sur_url, connect_args=connect_args)

    try:
        norte_counts, sur_counts = await asyncio.gather(
            _seed_postgres_shard(engine_norte, datasets[1]),
            _seed_postgres_shard(engine_sur, datasets[2]),
        )
        summary["regions"][1] = norte_counts
        summary["regions"][2] = sur_counts

        all_mongo_docs = datasets[1].mongo_logs + datasets[2].mongo_logs
        if all_mongo_docs:
            collection = get_analytics_collection()
            for i in range(0, len(all_mongo_docs), 2000):
                batch = sanitize_mongo_payload(all_mongo_docs[i : i + 2000])
                await collection.insert_many(batch)
    finally:
        await engine_norte.dispose()
        await engine_sur.dispose()
        close_mongo_client()

    return summary


def main() -> None:
    """CLI entrypoint to populate PostgreSQL shards and MongoDB with synthetic data."""
    logging.basicConfig(level=logging.INFO, format="%(asctime)s [%(levelname)s] %(message)s")
    parser = argparse.ArgumentParser(
        description="Generador Faker de 100,000 registros sintéticos para RodandoAndo."
    )
    parser.add_argument(
        "--total",
        type=int,
        default=100000,
        help="Total de registros relacionales a generar entre Norte y Sur (default: 100000).",
    )
    parser.add_argument(
        "--mongo-logs",
        type=int,
        default=5000,
        help="Cantidad de documentos analíticos para MongoDB (default: 5000).",
    )
    parser.add_argument("--seed", type=int, default=42, help="Semilla reproducible de Faker.")
    parser.add_argument(
        "--dry-run",
        action="store_true",
        help="Genera los 100,000 registros en memoria y muestra el resumen sin escribir en BD.",
    )
    args = parser.parse_args()

    result = asyncio.run(
        run_seeder(
            total_sql_records=args.total,
            mongo_logs=args.mongo_logs,
            seed=args.seed,
            dry_run=args.dry_run,
        )
    )
    logger.info("Seeder finalizado: %s", result)


if __name__ == "__main__":
    main()
