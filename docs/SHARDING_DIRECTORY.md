# Directorio de Fragmentos Horizontales (`region_id`)

## 1. Mapa de Nodos Regionales

| `region_id` | Zona Geográfica           | Contenedor PostgreSQL   | Base de Datos       | Puerto Local     | Rol                                                                  |
| :---------- | :------------------------ | :---------------------- | :------------------ | :--------------- | :------------------------------------------------------------------- |
| **`1`**     | Aguascalientes Zona Norte | `pg_nodo_norte_primary` | `rodandoando_norte` | `127.0.0.1:5433` | Nodo coordinador + Réplica WAL (`pg_nodo_replica_standby` en `5435`) |
| **`2`**     | Aguascalientes Zona Sur   | `pg_nodo_sur_shard`     | `rodandoando_sur`   | `127.0.0.1:5434` | Shard regional Sur independiente                                     |

## 2. Regla de Enrutamiento (`shard_key`)

- **Llave de partición:** `shard_key = SHA256(region_id + ":" + id_usuario)`
- **Colocalización:** Todas las entidades hijas (`vehiculo`, `taller`, `bitacora_personal`, `servicio_taller`) heredan el `region_id` de su nodo para resolver `JOIN` locales sin tráfico entre fragmentos.
- **Aislamiento físico:** Cada nodo aplica restricciones `CHECK (region_id = <nodo>)` sobre las 5 tablas para rechazar inserciones cruzadas.
