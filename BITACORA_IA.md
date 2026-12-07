## Bitácora de Uso de IA

### Registro 1
- **Fecha e integrante:** 2026-11-24 — Darely Quezada Guerrero
- **Herramienta:** Gemini
- **Propósito:** Estructurar y validar los scripts DDL de inicialización en PostgreSQL 16 (`postgres-norte/01_init.sql` y `postgres-sur/01_init.sql`) para las 5 tablas transaccionales (`usuario`, `vehiculo`, `taller`, `bitacora_personal`, `servicio_taller`), asegurando integridad referencial, fragmentación por región y soporte criptográfico con `pgcrypto`.
- **Resultado:**
  - **Aceptado:** Definición de las 5 tablas con tipos estrictos, restricciones `CHECK` (validación de `region_id`, odómetro no negativo, costos, calificaciones y estados de servicio), creación de 9 índices orientados a consultas por `region_id` y llaves foráneas, y habilitación de la extensión `pgcrypto`.
  - **Modificado:** Se replicó y adaptó el script para ambos nodos regionales (`region_id = 1` Zona Norte y `region_id = 2` Zona Sur) manteniendo consistencia de esquema para colocalización horizontal.
  - **Descartado:** Se omitieron tablas relacionales para adjuntos multimedia pesados, delegando dichos registros semiestructurados a MongoDB (`logs_y_metricas_analiticas`).
- **Verificación:** Ejecución limpia durante el arranque de los contenedores `pg_nodo_norte_primary` y `pg_nodo_sur_shard` mediante Docker Compose, comprobando en `psql` la creación de tablas (`\dt`), índices (`\di`) y extensión criptográfica (`\dx` y `\df pgp_*`) sin errores en los logs.
- **Commit relacionado:** `c2e9375` (`feat(db): implement DDL schema with CHECK constraints, regional indexes, and pgcrypto (#18) [IA: asistido y revisado]`)

### Registro 2
- **Fecha e integrante:** 2026-11-24 — Darely Quezada Guerrero
- **Herramienta:** Gemini
- **Propósito:** Estructurar y validar en PL/pgSQL las funciones de negocio y auditoría (`fn_calcular_costo_por_km`, `fn_calcular_hash_servicio`), procedimientos almacenados (`sp_registrar_servicio_taller`, `sp_cerrar_orden_taller`) y triggers de validación de odómetro y sellado SHA-256 (`trg_actualizar_kilometraje_bitacora`, `trg_actualizar_kilometraje_servicio`, `trg_auditoria_integridad_servicio`).
- **Resultado:**
  - **Aceptado:** Uso de `COALESCE` y `GREATEST(..., 1)` en `fn_calcular_costo_por_km` para prevenir divisiones entre cero; validación de consistencia de `region_id` entre vehículo, taller y orden dentro de `sp_registrar_servicio_taller`; cálculo automático del sello SHA-256 en trigger `BEFORE INSERT OR UPDATE` mediante `pgcrypto`.
  - **Modificado:** Se separó la ejecución de los triggers de kilometraje para cubrir tanto inserciones en `bitacora_personal` como inserciones/actualizaciones en `servicio_taller` sin bloquear cierres de orden cuando el odómetro no cambia.
  - **Descartado:** Se descartó calcular el hash SHA-256 únicamente en la capa de aplicación (Python), delegándolo a nivel de motor de base de datos mediante trigger para garantizar integridad incluso ante inserciones directas.
- **Verificación:** Compilación limpia en `pg_nodo_norte_primary`, comprobación de funciones y procedimientos en `psql` (`\df fn_*`, `\df sp_*`) y validación de los 5 eventos de disparo activos en `information_schema.triggers`.
- **Commit relacionado:** `084f437` (`feat(db): add PL/pgSQL functions, stored procedures, and audit/odometer triggers (#20) [IA: asistido y revisado]`)

### Registro 3
- **Fecha e integrante:** 2026-11-24 — Darely Quezada Guerrero
- **Herramienta:** Gemini
- **Propósito:** Verificar los tipos `bsonType` del validador `$jsonSchema` en MongoDB 7.0 y confirmar el uso de `NumberInt()` para enteros de 32 bits en `01_mongo_init.js`.
- **Resultado:**
  - **Aceptado:** Uso de `bsonType: 'int'` en el esquema y `NumberInt(1)` en el documento semilla `INICIALIZACION_SISTEMA` (ya que `mongosh` interpreta los números literales como `double` por defecto y habría fallado la validación).
  - **Modificado:** Definí manualmente dos índices separados en mi script, uno compuesto `{ tipo: 1, fecha_registro: -1 }` para consultas recientes por evento y otro simple `{ region_id: 1 }`, y dejé `contenido_json` como `bsonType: 'object'` abierto para admitir distintos formatos de telemetría.
  - **Descartado:** Descarté agregar expiración TTL sobre `fecha_registro` para conservar el historial analítico completo.
- **Verificación:** Inspección directa en `mongo_analitica` mediante `mongosh` (`db.getSiblingDB('rodandoando_analytics').logs_y_metricas_analiticas.find().toArray()`) confirmando la inserción del documento semilla.
- **Commit relacionado:** `f2c11c6` (`feat(db): add MongoDB init script and $jsonSchema validation (#21) [IA: asistido y revisado`)

### Registro 4
- **Fecha e integrante:** 2026-11-24 — Erick Alejandro Calderón Álvarez
- **Herramienta:** Antigravity (con integración MCP de Figma)
- **Propósito:** Traducir el prototipo de Figma (*Rodando Ando*) a una arquitectura modular en Flutter/Dart con widgets reutilizables, puntos de quiebre responsivos (`< 600px`, `600px–1024px`, `>= 1024px`), modo Oscuro/Claro, flujo de inicio de sesión y registro con avance de foco mediante `Enter`, y configuración de favicon web.
- **Resultado:**
  - **Aceptado:** Paleta de colores (`#0B0D0D`, `#141818`, `#D62E00`, `#F4F6F6`), escala de espaciados, modelos (`Vehiculo`, `Servicio`, `Gasto`), widgets comunes (`TorqueCard`, `IndicadorCard`, `EstadoBadge`, `ServicioCard`, `HealthBar`, `TorqueTextField`, `BrandLogo` — conservando el prefijo `Torque` en las cards/componentes ya que proviene del prototipo original en Figma, creado cuando aún no se definía el nombre final del proyecto), shell responsivo (`AppShell`), pantallas (`LoginScreen`, `RegistroScreen`, `GarajeScreen`, `AltaVehiculoScreen`, `ServiciosScreen`, `DetalleServicioScreen`, `GastosScreen`) y favicons (`favicon.svg`, `favicon.png`, `Icon-192.png`, `Icon-512.png`).
  - **Modificado:** Se renombró la marca inicial de `TORQUE.` a `RODANDO ANDO` (con `ANDO` en `#D62E00` sin punto), se unificaron las barras de salud y gráfica de gastos al rojo `#D62E00`, se ajustaron los estados/etiquetas neutras en Servicios y Detalle, se agregó efecto *hover* en el sidebar, se mostró la fecha y km estimado en la misma línea de *El próximo paso*, y se corrigió un desbordamiento vertical en `LoginScreen` envolviendo el formulario en `SingleChildScrollView`.
  - **Descartado:** Se eliminó el selector de región en `LoginScreen` por requerimiento del flujo, y se retiró la propiedad `_railDestinations` sin uso en `AppShell` al optar por un menú lateral y rail personalizados.
- **Verificación:**
  - Pruebas de widgets ejecutadas con `flutter test` en `test/widget_test.dart` (`All tests passed!`), validando el arranque de `RodandoAndoApp`, el avance de foco con `TextInputAction.next` y la navegación hacia `RegistroScreen`.
  - Revisión visual de las pantallas e iconos generados (`web/favicon.png`) frente a las capturas del prototipo en Figma.
- **Commit relacionado:** `4a60261` (`feat: implement Rodando Ando UI from Figma with light/dark theme, register screen and web favicon` — rama `feat/04-flutter-base-project-3-screens`)

### Registro 5
- **Fecha e integrante:** 2026-11-25 — Darely Quezada Guerrero
- **Herramienta:** Gemini
- **Propósito:** Contrastar los parámetros de arranque de PostgreSQL 16 para habilitar replicación física por streaming (`wal_level=replica`, `max_wal_senders`, `hot_standby=on`) y depurar el bloque `entrypoint` de inicialización automática con `pg_basebackup` en `pg_nodo_replica_standby`.
- **Resultado:**
  - **Aceptado:** Uso de la condición `service_healthy` en `depends_on` para asegurar que la réplica no ejecute `pg_basebackup` antes de que `pg_nodo_norte_primary` acepte conexiones, así como la asignación de permisos `0700` y propietario `postgres:postgres` sobre `/var/lib/postgresql/data`.
  - **Modificado:** Ajusté manualmente el mapeo de puertos a `127.0.0.1:<puerto>:5432` (5433, 5434 y 5435) para evitar colisiones con instancias locales de PostgreSQL en Linux Mint y restringir la exposición únicamente a localhost; también actualicé las rutas relativas de montaje hacia `./backend/docker/init-scripts/...` al consolidar el monorepo.
  - **Descartado:** Descarté mantener el esquema anterior de un solo nodo primario sin fragmentación (`postgres-primary`), reemplazándolo por la topología fragmentada Norte/Sur con réplica standby.
- **Verificación:** Validación de sintaxis con `docker compose config`, levantamiento de los 4 contenedores (`docker compose up -d`), inspección de salud (`Healthy`) y comprobación de ejecución de scripts en `docker-entrypoint-initdb.d`.
- **Commit relacionado:** `f0c65c7` (`feat(docker): configure Docker Compose orchestration for PostgreSQL regional shards, standby replica, and MongoDB (#16) [IA: asistido y revisado]`)

### Registro 6
- **Fecha e integrante:** 2026-11-25 — Darely Quezada Guerrero
- **Herramienta:** Gemini
- **Propósito:** Contrastar cómo garantizar el aislamiento físico a nivel de motor de base de datos en cada nodo regional de PostgreSQL 16 mientras se prepara la capa de enrutamiento en FastAPI, y estructurar la documentación técnica de `SHARDING_DIRECTORY.md`.
- **Resultado:**
  - **Aceptado:** Incorporación de restricciones `ALTER TABLE ... ADD CONSTRAINT ... CHECK (region_id = <nodo>)` sobre las 5 tablas en los scripts `01_init.sql` de Norte y Sur como defensa en profundidad ante posibles errores de enrutamiento en la API, y uso de `SHA256(region_id + ":" + id_usuario)` como llave determinística de partición.
  - **Modificado:** Ajusté manualmente los nombres de las restricciones sugeridas para seguir la convención de nomenclatura de nuestro esquema (`chk_<tabla>_region_norte` / `chk_<tabla>_region_sur`) y adapté la tabla de `docs/SHARDING_DIRECTORY.md` con los nombres reales de los contenedores (`pg_nodo_norte_primary`, `pg_nodo_sur_shard`) y puertos locales (`5433`, `5434`) definidos en nuestro `docker-compose.yml`.
  - **Descartado:** Descarté crear una tabla dinámica de catálogo de nodos en PostgreSQL, optando por un directorio estático documentado para mantener la topología simple y predecible entre los dos fragmentos regionales.
- **Verificación:** Ejecución de los `ALTER TABLE` sobre los contenedores activos (`pg_nodo_norte_primary` y `pg_nodo_sur_shard`) y prueba negativa de inserción cruzada (`region_id = 2` en Norte) confirmando el rechazo por `chk_usuario_region_norte`.
- **Commit relacionado:** `a03a5dc` (`feat(db): add regional sharding directory documentation and CHECK isolation constraints (#11) [IA: asistido y revisado]`)

### Registro 7
- **Fecha e integrante:** 2026-11-27 — Darely Quezada Guerrero
- **Herramienta:** Gemini
- **Propósito:** Estructurar el archivo YAML del pipeline de Integración Continua (`.github/workflows/ci_pipeline.yml`) para automatizar la verificación de estilo (`ruff`), auditoría de seguridad (`bandit`) y pruebas unitarias (`pytest`).
- **Resultado:**
  - **Aceptado:** Configuración de triggers en `push` y `pull_request` sobre `main`, `develop` y ramas `feat/**`, instalando dependencias sobre `ubuntu-latest` con Python 3.12.
  - **Modificado:** Se incorporaron validaciones condicionales (`if [ -d backend ]`) en los pasos de ejecución para evitar fallos del pipeline mientras se integra el código base del backend en el repositorio.
  - **Descartado:** Se descartó omitir la auditoría de seguridad en el flujo inicial, dejando `bandit -r backend/app -ll` activo desde la primera configuración.
- **Verificación:** Ejecución automática del workflow **CI Pipeline - RodandoAndo** en la pestaña **Actions** de GitHub tras el push (`facf9a6`), finalizando sin errores.
- **Commit relacionado:** `facf9a6` (`ci(github): add GitHub Actions workflow with ruff, bandit, and pytest (#23) [IA: generado y revisado]`)

### Registro 8
- **Fecha e integrante:** 2026-12-01 — Erick Alejandro Calderón Álvarez
- **Herramienta:** Antigravity, Gemini
- **Propósito:** Desarrollar el script generador en Python con `Faker` (`seeder_faker.py`) integrado a la arquitectura modular por capas del backend FastAPI (`core/`, `db/`, `models/`, `schemas/`, `routers/`, `services/`, `tests/`, `Dockerfile` y `requirements.txt`), garantizando compatibilidad con los triggers de odómetro/auditoría en PostgreSQL, aislamiento horizontal por `region_id`, esquema `$jsonSchema` en MongoDB y cumplimiento del pipeline de CI (`ruff`, `bandit` y `pytest`).
- **Resultado:**
  - **Aceptado:** Se creó la estructura completa de `backend/` (`config.py`, `security.py` con Argon2id/JWT/RBAC, `postgres.py`, `mongodb.py`, modelos ORM de las 5 tablas, esquemas Pydantic v2 con validación anti-inyección SQL, routers `auth`, `vehiculos`, `bitacora`, `talleres` y `analytics`, `analytics_service.py` con Pandas y 3 gráficas Matplotlib, `seeder_faker.py`, `Dockerfile` non-root y 4 módulos de pruebas en `backend/tests/`). El seeder genera exactamente 100,000 registros SQL (`5,000` usuarios, `500` talleres, `10,000` vehículos, `60,000` bitácoras y `24,500` servicios divididos 50k Norte / 50k Sur) más `5,000` documentos en `logs_y_metricas_analiticas`.
  - **Modificado:** Se migraron las dependencias `Depends(...)` de FastAPI al patrón `Annotated[..., Depends(...)]` para resolver advertencias `B008` de Ruff; se agregó `sqlalchemy[asyncio]` en `requirements.txt` para incluir `greenlet`; se sustituyeron las inserciones SQL crudas con `text()` en `_insert_batches` por `sqlalchemy.insert(Model)` por lotes para compatibilidad de tipos `Decimal` en pruebas SQLite y mayor velocidad con `insertmanyvalues` en PostgreSQL; y se ajustó la aserción regional en `test_seeder_faker.py` para considerar redondeos impares al escalar lotes pequeños.
  - **Descartado:** No se sobrescribieron `docker-compose.yml`, `.github/workflows/ci_pipeline.yml` ni los scripts de `backend/docker/init-scripts/` ya integrados en `main` para evitar conflictos de fusión; tampoco se incluyó el archivo local `.coverage` en el commit.
- **Verificación:**
  - Linter PEP 8 ejecutado con `python -m ruff check backend/` (`All checks passed!`).
  - Análisis estático de seguridad ejecutado con `python -m bandit -r backend/app -ll` (`No issues identified.`).
  - Suite de pruebas ejecutada con `python -m pytest backend/tests -v --cov=backend/app` (`12 passed in 4.74s`, `82%` de cobertura total), validando RBAC (`403` para `CONDUCTOR` en rutas de `TALLER`), rechazo `422` en Pydantic v2, generación de las 3 gráficas PNG en Matplotlib e integridad de 100k registros.
  - Ejecución CLI verificada con `python -m app.services.seeder_faker --total 100000 --mongo-logs 5000 --seed 42 --dry-run` (`50,000` registros en región `1` y `50,000` en región `2` + `5,000` logs MongoDB).
- **Commit relacionado:** `35c9940` (`feat(backend): add FastAPI modular backend, pytest suite, and 100k Faker seeder #13` — rama `feat/13-feat-03-synthetic-data-generator`)

### Registro 9
- **Fecha e integrante:** 2026-12-01 — Darely Quezada Guerrero
- **Herramienta:** Antigravity IDE
- **Propósito:** Acelerar la maquetación base de las pantallas del rol Taller en Flutter reutilizando los componentes ya existentes del flujo de Conductor y alineando los formularios operativos con las entidades del sistema.
- **Resultado:**
  - **Aceptado:** Estructura base de widgets para el panel principal del taller (tarjetas de indicadores operativos y gráficas de barras de servicios más solicitados) y parametrización de vistas compartidas por rol (`CONDUCTOR` / `TALLER`) para el detalle de vehículo, historial de servicios y perfil.
  - **Modificado:** Ajusté manualmente la disposición responsiva y el espaciado entre tarjetas para vista móvil Android y escritorio, refiné los textos y etiquetas de los formularios de atención y alineé los modelos mock con los atributos reales de `taller`, `servicio_taller` y `vehiculo`.
  - **Descartado:** Descarté crear pantallas duplicadas independientes para el detalle de vehículo y el perfil del taller que sugería inicialmente el asistente, optando por reutilizar los componentes existentes mediante control de rol para mantener el código más limpio y fácil de mantener.
- **Verificación:** Ejecución y recorrido funcional completo en emulador Android y escritorio/web probando inicio de sesión, cambio de rol, navegación entre pantallas de Conductor y Taller y responsividad de formularios.
- **Commit relacionado:** `4515b96`(`feat(frontend): add workshop role screens (#14) [IA: generado y revisado]`)

### Registro 10
- **Fecha e integrante:** 2026-12-02 — Darely Quezada Guerrero
- **Herramienta:** Gemini
- **Propósito:** Consultar sintaxis específica de bloques `DO $$` idempotentes en PostgreSQL 16 y funciones nativas de manipulación de cadenas (`SPLIT_PART`, `REPEAT`, `CONCAT`) para implementar el enmascaramiento de datos personales dentro del script `02_roles_y_enmascaramiento.sh`.
- **Resultado:**
  - **Aceptado:** Ejemplos de sintaxis para la verificación condicional de existencia de roles (`pg_catalog.pg_roles`) y el uso de funciones de cadenas para formatear el ocultamiento parcial de correos electrónicos, números VIN y teléfonos.
  - **Modificado:** Integré manualmente esos fragmentos dentro de mi script de inicialización para los nodos de Zona Norte y Zona Sur, definí directamente la matriz de privilegios (`rodando_admin`, `rodando_app` con solo `SELECT, INSERT, UPDATE` y `replicator`), ajusté los permisos sobre secuencias y procedimientos almacenados, y configuré las credenciales en `docker-compose.yml` y `.env.example`.
  - **Descartado:** Descarté sugerencias de otorgar permisos `DELETE` al rol operativo de la API y propuestas de generar vistas complejas adicionales que no correspondían con el modelo de 5 tablas ni con el diseño de la Segunda Entrega.
- **Verificación:** Ejecución limpia en Docker Compose (`pg_nodo_norte_primary`, `pg_nodo_sur_shard` y `pg_nodo_replica_standby`), validación de atributos de roles con `\du`, pruebas de denegación de `DROP TABLE` y `DELETE` para `rodando_app`, y comprobación transaccional (`BEGIN ... ROLLBACK`) del enmascaramiento en ambas vistas (evidencias adjuntas en el issue #34).
- **Commit relacionado:** `8b92c02` (`feat(security): implement PostgreSQL least-privilege roles and data masking views (#34) [IA: asistido y revisado]`)

### Registro 11
- **Fecha e integrante:** 2026-12-02 — Erick Alejandro Calderón Álvarez
- **Herramienta:** Antigravity
- **Propósito:** Completar e integrar la capa intermedia REST `api_backend_fastapi` (`[FEAT-002]`) con autenticación JWT por roles (`CONDUCTOR` / `TALLER`), enrutamiento regional dinámico hacia los shards de PostgreSQL y MongoDB bajo el rol de mínimo privilegio (`rodando_app`), manejo limpio de errores de conexión, configuración de Ruff/Pytest y verificación de arranque completo con Docker Compose y Postman.
- **Resultado:**
  - **Aceptado:** Se agregó `backend/pyproject.toml` (reglas Ruff `E`, `F`, `B`, `I`, `UP`, `RUF` para Python 3.12 y configuración `pytest`), `ShardSessionFactory` en `postgres.py` para enrutar por `region_id` desde el payload o token JWT, creación automática opcional de perfil `taller` al registrar usuarios `TALLER` en `POST /auth/register`, endpoint `GET /auth/me`, endpoint `GET /analytics/logs` contra MongoDB, validación de consistencia regional (`422`), manejador `503 Service Unavailable` en `main.py` ante fallos de BD, archivo `.gitattributes` (`*.sh text eol=lf`) y pruebas en `test_openapi_and_routing.py`.
  - **Modificado:** Se corrigió `auth.py` para resolver el shard regional desde `payload.region_id` en lugar de un parámetro query fijo (`?region_id=1`), se actualizó `config.py` para cargar `.env` tanto desde `backend/` como desde la raíz (`("../.env")`), se agregó la bandera `use_read_replica` (por defecto `False`) para evitar fallos si la réplica standby no está sincronizada, se convirtieron a `LF` los scripts `.sh` de `backend/docker/init-scripts/` (cuyo `CRLF` bloqueaba la inicialización de tablas, roles y replicación en `pg_nodo_norte_primary` y `pg_nodo_sur_shard`), y se añadieron exclusiones Python (`.venv/`, `.coverage`, `__pycache__/`, `.pytest_cache/`, `.ruff_cache/`) en `.gitignore`.
  - **Descartado:** No se incluyeron en el repositorio `.env`, `backend/.venv` ni `.coverage` para proteger credenciales locales y mantener limpio el historial de Git.
- **Verificación:**
  - Linter ejecutado con `python -m ruff check backend/` (`All checks passed!`).
  - Análisis de seguridad ejecutado con `python -m bandit -r backend/app -ll` (`No issues identified.`).
  - Pruebas automatizadas ejecutadas con `python -m pytest backend/tests -v --cov=backend/app` (`15 passed in 13.48s`, `83%` de cobertura total), validando `/docs`, `/redoc`, `/openapi.json`, `/health`, registro/login en Norte y Sur, `/auth/me`, RBAC (`403` para `CONDUCTOR` en rutas de `TALLER`), validación `422` y filtrado regional en MongoDB.
  - Verificación en vivo con Docker (`docker compose down -v && docker compose up -d`): los 5 contenedores (`api_backend_fastapi`, `pg_nodo_norte_primary`, `pg_nodo_sur_shard`, `pg_nodo_replica_standby`, `mongo_analitica`) en estado `healthy` y pruebas reales sobre `http://127.0.0.1:8000` (`POST /auth/register` `201`, `POST /auth/login` `200`, `GET /auth/me` `200`).
- **Commit relacionado:** `42a3d7e` (`feat(backend): configure FastAPI architecture, JWT RBAC auth, regional routing and OpenAPI docs #12` — rama `feat/12-feat-002-fastapi-rbac-jwt`)

### Registro 12
- **Fecha e integrante:** 2026-12-03 — Erick Alejandro Calderón Álvarez
- **Herramienta:** Antigravity
- **Propósito:** Incorporar validación sintáctica y de entregabilidad (MX) con `email-validator`, normalización automática de correos, persistencia segura de tokens de verificación mediante hash SHA-256 con expiración configurable, límite de reenvíos por correo/IP y pruebas unitarias e integración manteniendo el aislamiento regional Norte/Sur y los roles de mínimo privilegio en PostgreSQL.
- **Resultado:**
  - **Aceptado:** Nuevas variables de configuración en `backend/app/core/config.py`, servicio `backend/app/services/email_service.py` (`normalize_and_validate_email`, `generate_verification_token`, `hash_verification_token`, `ResendRateLimiter`, `send_verification_email`), modelo `EmailVerificationToken` y campo `email_verificado` en `Usuario`, actualización de scripts SQL y permisos (`01_init.sql` y `02_roles_y_enmascaramiento.sh` en nodos Norte y Sur), normalización y nuevos esquemas en `backend/app/schemas/auth.py`, endpoints en `backend/app/routers/auth.py` (`POST /auth/register`, `PATCH /auth/email`, `POST /auth/resend-verification`, `GET /auth/verify-email` y `POST /auth/verify-email` con `UPDATE` condicional atómico) y pruebas en `backend/tests/test_email_verification.py`.
  - **Modificado:** Se añadió salida al logger `uvicorn.error` en modo local sin SMTP en `send_verification_email` para garantizar visibilidad del enlace en logs de Docker; se actualizó el código `422` a `status.HTTP_422_UNPROCESSABLE_CONTENT` en `backend/app/routers/auth.py`; se dejó `require_verified_email_for_login = False` por defecto (configurable por entorno) para compatibilidad con el flujo previo; y en `test_email_verification.py` se usó un dominio no reservado (`sin-mx-ejemplo.mx`) para ejercitar la validación MX después de la capa Pydantic.
  - **Descartado:** Se descartó almacenar tokens en texto plano y consumir tokens directamente en peticiones `GET /auth/verify-email` (reemplazado por página intermedia con botón hacia `POST /auth/verify-email` para evitar falsos consumos por escáneres de correo), así como usar sentencias `DELETE` al invalidar tokens previos para respetar los permisos `SELECT, INSERT, UPDATE` del rol operativo `rodando_app`.
- **Verificación:**
  - Verificación de saltos de línea `LF` en `backend/docker/init-scripts/**/*.sh` (`SH line endings OK (LF)`).
  - Análisis estático ejecutado con `ruff check backend/` (`All checks passed!`).
  - Análisis de seguridad ejecutado con `bandit -r backend/app -ll` (`No issues identified.`, 2292 líneas escaneadas).
  - Pruebas unitarias y de integración ejecutadas con `pytest backend/tests -v --cov=backend/app` (`20 passed` en 14.51s, `85%` de cobertura total, incluyendo `backend/tests/test_email_verification.py`).
- **Commit relacionado:** `c5d2d31` (`feat(backend): add email validation, MX check and token verification flow #40` — rama `feat/06-backend-email-validation`)

### Registro 13
- **Fecha e integrante:** 2026-12-03 — Darely Quezada Guerrero
- **Herramienta:** Gemini
- **Propósito:** Consultar la estructura de triggers `BEFORE INSERT OR UPDATE` con `pgcrypto` (`pgp_sym_encrypt` / `pgp_sym_decrypt`) en PostgreSQL 16 y diseñar la firma digital asimétrica Ed25519 con canonicalización JSON en FastAPI (`cryptography`).
- **Resultado:**
  - **Aceptado:** Uso de `pgp_sym_encrypt` con algoritmo AES-256 en trigger de base de datos, serialización canónica (`sort_keys=True, separators=(",", ":")`) previa a la firma Ed25519, y pruebas de detección de alteración (*tampering*) en `test_digital_signature.py`.
  - **Modificado:** Adapté el script `03_cifrado_simetrico.sh` a ambos nodos regionales (`postgres-norte` y `postgres-sur`) asignando permisos al rol `rodando_app`, ajusté el formato multilínea PEM (`\n`) en `.env` y `docker-compose.yml` para evitar errores de parseo en `load_pem_private_key`, corregí los imports en `schemas/taller.py` y `routers/talleres.py` para cumplir con `ruff`, y generé las llaves criptográficas locales fuera del control de versiones.
  - **Descartado:** Descarté propuestas de almacenamiento de archivos `.pem` físicos dentro de la imagen Docker y algoritmos asimétricos con mayor sobrecarga como RSA-4096.
- **Verificación:** Prueba transaccional en PostgreSQL con `rodando_app`, validación de emisión y verificación de certificados en Swagger UI (`/docs`) con casos positivo y de manipulación, y ejecución exitosa de `pytest` y `ruff` (evidencias adjuntas en el issue #33).
- **Commit relacionado:** `422ecea`(`feat(security): implement pgcrypto symmetric encryption and Ed25519 digital signatures (#33) [IA: asistido y revisado]`)

### Registro 14
- **Fecha e integrante:** 2026-12-03 — Erick Alejandro Calderón Álvarez
- **Herramienta:** Antigravity
- **Propósito:** Incorporar el paquete `geolocator`, declarar permisos nativos por plataforma, desacoplar la lógica de permisos y cálculo de distancias en un servicio reutilizable (`LocationService`), ampliar `TallerRepository` con filtrado regional y mostrar los talleres cercanos dentro de `GarajeScreen` asegurando compatibilidad en Android, Web y Escritorio.
- **Resultado:**
  - **Aceptado:** Dependencia `geolocator: ^14.1.2` en `frontend/pubspec.yaml`, permisos `ACCESS_FINE_LOCATION` y `ACCESS_COARSE_LOCATION` en `frontend/android/app/src/main/AndroidManifest.xml`, `NSLocationWhenInUseUsageDescription` en `frontend/ios/Runner/Info.plist`, servicio `GeolocatorLocationService` junto con `calcularDistanciaKm` y `ordenarTalleresPorCercania` en `frontend/lib/core/services/location_service.dart`, método `listar({int? regionId})` en `TallerRepository`/`MockTallerRepository`, propiedad `talleresDisponibles` en `AppSessionController`, talleres distribuidos por región en `MockDatabase`, componente `TalleresCercanosSection` integrado en `GarajeScreen` y suite de pruebas en `frontend/test/location_dashboard_test.dart`.
  - **Modificado:** Se delegó la activación de la consulta GPS en Android/iOS a la acción explícita del usuario (**Usar GPS** / **Permitir ubicación**) para seguir buenas prácticas de permisos en móvil y evitar bloqueos por canales nativos durante `pumpAndSettle` en `flutter test`; se ajustó el color de estado activo a `colorScheme.secondary`, el tema de prueba a `AppTheme.dark` y el constructor de `GeolocatorLocationService` para satisfacer `prefer_initializing_formals`.
  - **Descartado:** Se descartó invocar automáticamente `Geolocator` al montar `GarajeScreen` y ejecutar diálogos de permisos GPS o llamadas a `openAppSettings`/`openLocationSettings` en Web y Escritorio, protegiendo todas las operaciones con manejo explícito de `MissingPluginException`, `UnsupportedError`, `TimeoutException` y `PlatformException`.
- **Verificación:**
  - Análisis estático ejecutado con `flutter analyze` en `frontend/` (`No issues found!`).
  - Pruebas unitarias y de widgets ejecutadas con `flutter test` en `frontend/` (`All tests passed!` — 11 pruebas aprobadas entre `test/location_dashboard_test.dart` y `test/widget_test.dart`), cubriendo ordenamiento Haversine, modo Web/Escritorio, estados de permiso (`denegado`, `denegadoPermanente`, `servicioDesactivado`, `concedido`) y responsividad en `320x700`, `320x640`, `640x320`, `390x844` y `844x390` sin desbordamiento.
- **Commit relacionado:** `abbbe0e` (`feat(frontend): integrate GPS geolocation, permission handling and region filter in driver dashboard #15` — rama `feat/005-driver-dashboard-gps-permissions`)

### Registro 15
- **Fecha e integrante:** 2026-12-04 — Darely Quezada Guerrero
- **Herramienta:** Gemini
- **Propósito:** Estructurar el script de generación de certificados X.509 con SAN mediante OpenSSL, las reglas `hostnossl` / `hostssl` de `pg_hba.conf` en PostgreSQL 16 y los parámetros TLS de arranque para `mongod` 7.0 y Uvicorn.
- **Resultado:**
  - **Aceptado:** Uso de certificado CA raíz compartido con SANs para los 5 contenedores, copia de certificados a `$PGDATA` con permisos `0600` propiedad de `postgres` en `00_enable_ssl.sh`, y activación de `--tlsMode requireTLS` en MongoDB.
  - **Modificado:** Ajusté `--tlsAllowConnectionsWithoutCertificates` en `mongo_analitica` para evitar exigir certificados de cliente mTLS en los healthchecks internos, adapté los permisos de lectura para `appuser` en FastAPI, y agregué el soporte condicional de `tlsCAFile` en `backend/app/db/mongodb.py`.
  - **Descartado:** Descarté almacenar archivos `.key` o `.pem` generados dentro del repositorio Git y deshabilitar la verificación SSL en los pools de producción.
- **Verificación:** Pruebas reales de rechazo de conexiones sin cifrar y negociación `TLSv1.3` en PostgreSQL, MongoDB y FastAPI (evidencias adjuntas en el issue #32), más validación de `pytest` y `ruff`.
- **Commit relacionado:** `94a4665` (`feat(security): enforce TLS/SSL across FastAPI, PostgreSQL and MongoDB (#32) [IA: asistido y revisado]`)

### Registro 16
- **Fecha e integrante:** 2026-12-04 — Darely Quezada Guerrero
- **Herramienta:** Gemini
- **Propósito:** Estructurar el script automatizado de hardening en Linux (`UFW`, `sshd_config.d`, `Tailscale`), validar las directivas de endurecimiento de contenedores en `docker-compose.yml` (`cap_drop`, `read_only`, `tmpfs`) y diagnosticar permisos de certificados TLS locales tras la integración de TLS/SSL.
- **Resultado:**
  - **Aceptado:** Estructura base de `backend/docker/security/hardening_host.sh` y montajes volátiles `tmpfs` en `docker-compose.yml` para evitar fallos de escritura en Matplotlib y Pytest bajo `read_only: true`.
  - **Modificado:** Se agregó la creación explícita de `/run/sshd` con permisos `0755` en el script de host para eliminar advertencias de `sshd`, y se configuró `${TAILSCALE_IP:-127.0.0.1}` mediante `.env` local para exponer la API únicamente en la interfaz privada VPN sin hardcodear IPs en el repositorio.
  - **Descartado:** Exposición directa de puertos de bases de datos (`5432`, `27017`) hacia interfaces externas o uso de llaves privadas compartidas.
- **Verificación:** Ejecución real en Linux Mint (`ThinkPad E14`), inspección de seguridad con `docker inspect`, auditoría de reglas de firewall con `sudo ufw status verbose`, prueba de autenticación SSH no interactiva (`ssh -o BatchMode=yes`) con llave **Ed25519**, `tailscale ping` y consumo HTTPS remoto (`curl -k https://100.86.133.113:8000/health` -> `status: ok`) desde el nodo remoto de Erick.
- **Commit relacionado:** `65aca54` (`feat(security): harden containers, UFW firewall, SSH Ed25519 and Tailscale VPN (#35)`)

### Registro 17
- **Fecha e integrante:** 2026-12-04 — Darely Quezada Guerrero
- **Herramienta:** Gemini
- **Propósito:** Consultar la sintaxis de expresiones regulares (`failregex`) compatibles con `Fail2Ban` para el formato de bitácoras de acceso de FastAPI y revisar las banderas de filtrado de `tcpdump` para inspección de paquetes TLS.
- **Resultado:**
  - **Aceptado:** Referencia sintáctica de la etiqueta `<HOST>` y parámetros de captura en consola (`-nn`, `-A`, `-w`) para validar el cifrado de paquetes en el puerto `8000`.
  - **Modificado:** La arquitectura de las cárceles (`sshd` y `rodandoando-api-auth`), los umbrales de bloqueo (`maxretry`, `findtime`, `bantime`), los permisos de directorios de bitácoras (`10001:10001`) y el script de automatización (`setup_ids_logging.sh`) fueron diseñados y ajustados directamente según la topología del servidor y los lineamientos de seguridad del equipo.
  - **Descartado:** Sugerencias genéricas de configuración que no contemplaban el entorno de contenedores ni las rutas específicas de auditoría del host.
- **Verificación:** Pruebas funcionales directas en Linux, validación de sintaxis con `fail2ban-client`, simulación controlada de baneo y desbaneo, auditoría manual de `/var/log/ufw.log`, `/var/log/fail2ban.log` y logs de contenedores, así como análisis de tráfico `.pcap` para confirmar ausencia de datos en texto plano.
- **Commit relacionado:** `1a9399a` (`feat(security): configure Fail2Ban IDS, access logs and TLS traffic analysis (#36)`)

## Bitácora de IA
- **Fecha e integrante:** 2026-12-05 | Darely Quezada Guerrero
- **Herramienta:** Gemini
- **Propósito:** Consultar enfoques de remediación para los hallazgos detectados en la auditoría de seguridad (`pip-audit`, Trivy, OWASP ZAP y Nmap) del issue #37, validar la compatibilidad al actualizar dependencias (`cryptography` y `pytest`).
- **Resultado:**
  - **Ajustado y adoptado:** Actualización puntual de `cryptography` y `pytest` en `backend/requirements.txt` preservando la compatibilidad con FastAPI y OpenTelemetry, incorporación de cabeceras HTTP defensivas en `backend/app/main.py` (`Content-Security-Policy`, `X-Content-Type-Options`, `Permissions-Policy`, `Cross-Origin-Resource-Policy` / `Cross-Origin-Embedder-Policy`) y ajustes puntuales de endurecimiento en `backend/Dockerfile`.
  - **Descartado:** Reglas de cabecera excesivamente estrictas sobre las rutas de documentación interactiva (`/docs`, `/redoc` y `/openapi.json`) que impedían renderizar Swagger UI en local durante las pruebas funcionales.
- **Verificación:** Re-ejecución de `pip-audit -r backend/requirements.txt` (`No known vulnerabilities found`), nuevo escaneo de imagen con Trivy (`0` vulnerabilidades críticas/altas), re-escaneo DAST con OWASP ZAP sobre `https://127.0.0.1:8000`, comprobación de puertos abiertos con `nmap` y ejecución íntegra de `pytest` en el backend.
- **Commit relacionado:** `f5279d6`(`chore(security): remediate dependency CVEs, harden Docker build and add HTTP security headers (#37)[IA: asistido y revisado]`)

### Registro 18
- **Fecha e integrante:** 2026-12-06 — Darely Quezada Guerrero
- **Herramienta:** Gemini
- **Propósito:** Estructurar y depurar el script `scripts/ha_replication/04_monitoreo_y_respaldo.sh` para cubrir monitoreo de nodos, conexiones/replicación, almacenamiento, respaldos lógicos/físicos y pruebas de recuperación en PostgreSQL y MongoDB (requerimiento IV.a.6 de Ingeniería de Datos I).
- **Resultado:**
  - **Aceptado:** Incorporación de `docker inspect`, detalle de sesiones en `pg_stat_activity`, estadísticas de `logs_y_metricas_analiticas`, `--checkpoint=fast` en `pg_basebackup`, conexión `--uri` con TLS en `mongodump`/`mongorestore`, y prueba de restauración de un registro alterado/borrado (`id_registro=1`) en `bitacora_personal` deshabilitando temporalmente triggers en la base temporal de prueba.
  - **Modificado:** Se consolidó todo el flujo operativo (monitoreo, conexiones/replicación, crecimiento de almacenamiento, respaldos lógicos/físicos, restauración en bases temporales y limpieza posterior) dentro de `scripts/ha_replication/04_monitoreo_y_respaldo.sh` para hacerlo reproducible y seguro sin exponer secretos.
  - **Descartado:** Pasar `--tls` como flag directo en `mongodump`/`mongorestore` (rechazado por la CLI de `database-tools` en favor de la cadena `--uri` con `tls=true&tlsCAFile=/certs/ca.crt`), y reinsertar el registro histórico dejando activo `fn_trg_actualizar_kilometraje()` sobre la base temporal de prueba.
- **Verificación:** Ejecución completa de `./scripts/ha_replication/04_monitoreo_y_respaldo.sh` sobre el clúster en ejecución (`api_backend_fastapi`, `mongo_analitica`, `pg_nodo_norte_primary`, `pg_nodo_sur_shard` y `pg_nodo_replica_standby`), comprobando estado `healthy`, replicación `streaming` con `lag_bytes = 0`, respaldos en `backups/YYYYMMDD_HHMMSS/` y recuperación exacta del registro de prueba antes de eliminar las bases temporales.
- **Commit relacionado:** `9bffbe6` (`feat(db): add monitoring, backup and recovery test script (#58) [IA: asistido y revisado]`)

### Registro 19
- **Fecha e integrante:** 2026-12-05 — Darely Quezada Guerrero
- **Herramienta:** Gemini
- **Propósito:** Contrastar opciones de certificados TLS sobre Tailscale, revisar el enfoque de los scripts operativos para la demo (reinicio de stack, siembra de 100k registros y ejecución de Flutter en Linux/Windows) y afinar la redacción del PR vinculado a #54.
- **Resultado:**
  - **Aceptado:** Refinamiento de los valores por defecto de TLS en `docker-compose.yml` (`/certs/server.crt` y `/certs/server.key`), estructura de flags para los scripts de demostración y ejecución multiplataforma de Flutter (`restart_stack.sh`, `seed_demo_100k.sh`, `run_flutter_dev.sh`, `run_flutter_dev.ps1`, `install_local_ca.sh`, `install_local_ca.ps1`), y pulido de la descripción del PR hacia #54.
  - **Modificado:** Se conservó la CA interna (`ca.crt`) y los certificados en `./backend/docker/certs` configurados con SAN para `100.86.133.113` y `darely-thinkpad-e14.tailfffa10.ts.net`, retirando el montaje innecesario de `/certs/tailscale` en `docker-compose.yml`.
  - **Descartado:** Emisión automática mediante `tailscale cert` en `api_backend_fastapi` al confirmar el error `500 Internal Server Error: your Tailscale account does not support getting TLS certs`.
- **Verificación:** Prueba de `sudo tailscale cert darely-thinkpad-e14.tailfffa10.ts.net`, revisión del SAN de `server.crt` con `openssl x509`, comprobación de salud de los contenedores y validación de conectividad y flujo de Git/PR.
- **Commit relacionado:** `f5279d6` (`chore(security): remediate dependency CVEs, harden Docker build and add HTTP security headers (#37) [IA: asistido y revisado]`)

### Registro 20
- **Fecha e integrante:** 2026-12-06 — `darelyquezada` (autor indicado por Git)
- **Herramienta:** No identificada en el mensaje ni en los metadatos del commit.
- **Propósito:** Registrar retrospectivamente el cambio que incorporó excepciones de dominio, sanitización de payloads MongoDB, persistencia SQLite y sincronización local de bitácoras, además de ampliar las verificaciones de CI.
- **Resultado:**
  - **Cambio comprobado:** El diff incorpora excepciones personalizadas, rechazo de claves MongoDB con operadores/nombres no permitidos, caché y cola SQLite para sincronización, y pasos de CI para análisis, auditoría de dependencias, pruebas con umbral de cobertura y generador sintético.
  - **Alcance de IA acreditado:** El asunto del commit contiene `[IA: asistido]`. No especifica herramienta, sugerencias concretas ni revisión de código.
- **Verificación:** El diff muestra pruebas añadidas y comandos configurados en CI; el metadato del commit no acredita el resultado de una ejecución de esas pruebas.
- **Commit relacionado:** `d9bf16e` (`feat(platform): add custom exceptions, NoSQL sanitizer, SQLite persistence and CI checks (#56) [IA: asistido]`)

### Registro 21
- **Fecha e integrante:** 2026-12-06 — `Erick Calderon` (autor indicado por Git)
- **Herramienta:** Uso de IA no indicado en los metadatos revisados.
- **Propósito:** Dejar constancia del ajuste de visibilidad de vehículos dados de baja.
- **Resultado:**
  - **Cambio comprobado:** El backend y los repositorios filtran vehículos inactivos de los listados de vehículos activos; el mensaje de confirmación explica que el historial de mantenimiento permanece conservado.
  - **Trazabilidad:** El mensaje del commit no declara uso de IA; el historial no permite confirmar ni negar su participación.
- **Verificación:** El commit modifica pruebas de baja lógica. No se atribuye un resultado de ejecución que no conste en el metadato consultado.
- **Commit relacionado:** `aadf7ba` (`fix(platform): hide deactivated vehicles from UI while keeping DB history`)

### Registro 22
- **Fecha e integrante:** 2026-12-06 — `Erick Calderon` (autor indicado por Git)
- **Herramienta:** Uso de IA no indicado en los metadatos revisados.
- **Propósito:** Registrar el flujo de registro de vehículos desde las pantallas de taller y la reorganización de sus formularios.
- **Resultado:**
  - **Cambio comprobado:** La vista de vehículos del taller permite abrir el formulario de alta; el formulario también se puede abrir desde el flujo de creación de una orden cuando no hay vehículos disponibles. Los formularios se presentan como diálogo en pantallas anchas y como hoja inferior en pantallas pequeñas.
  - **Trazabilidad:** El mensaje del commit no declara uso de IA; no se infiere una herramienta o participación no documentada.
- **Verificación:** El commit incorpora pruebas de widgets relacionadas con el flujo de taller; el historial consultado no prueba el resultado de su ejecución en ese commit.
- **Commit relacionado:** `9557918` (`fix(platform): allow workshop vehicle registration and optimize TALLER loading`)

### Registro 23
- **Fecha e integrante:** 2026-12-06 — `Erick Calderon` (autor indicado por Git)
- **Herramienta:** Uso de IA no indicado en los metadatos revisados.
- **Propósito:** Documentar el enriquecimiento de las respuestas de vehículos y órdenes de servicio con datos relacionados.
- **Resultado:**
  - **Cambio comprobado:** Los esquemas y endpoints agregan información de propietario, vehículo y taller —incluidos nombre, correo, VIN, resumen del vehículo y dirección del taller— y el cliente Flutter envía el correo del propietario cuando corresponde.
  - **Trazabilidad:** El mensaje del commit no declara uso de IA; los metadatos disponibles no identifican una herramienta.
- **Verificación:** El commit modifica pruebas de API y widgets; no se registra aquí un resultado de ejecución no acreditado.
- **Commit relacionado:** `f923d76` (`fix(platform): enrich owner, vehicle and workshop metadata on services and vehicles`)

### Registro 24
- **Fecha e integrante:** 2026-12-06 — `Erick Calderon` (autor indicado por Git)
- **Herramienta:** Uso de IA no indicado en los metadatos revisados.
- **Propósito:** Registrar el aislamiento de las bases SQLite usadas por pruebas Flutter paralelas.
- **Resultado:**
  - **Cambio comprobado:** El servicio local acepta una ruta de base de datos configurable y conserva la ruta persistente por defecto; las pruebas pasan una ruta SQLite en memoria para separar sus instancias.
  - **Trazabilidad:** El mensaje del commit no declara uso de IA; no se presume participación a partir del contenido técnico.
- **Verificación:** El diff actualiza pruebas de base de datos e integración para emplear instancias en memoria; los metadatos del commit no incluyen el resultado de CI.
- **Commit relacionado:** `0188641` (`fix(ci): isolate SQLite database instances in parallel Flutter tests`)

### Registro 25
- **Fecha e integrante:** 2026-12-06 — `Erick Calderon` (autor indicado por Git)
- **Herramienta:** Uso de IA no indicado en los metadatos revisados.
- **Propósito:** Registrar la actualización de la versión de Flutter configurada para el workflow de CI.
- **Resultado:**
  - **Cambio comprobado:** El workflow actualiza la versión de Flutter configurada de `3.35.7` a `3.47.4`; el asunto del commit relaciona el cambio con el requisito de Dart indicado allí.
  - **Trazabilidad:** El mensaje del commit no declara uso de IA y el diff solo muestra el cambio de versión del workflow.
- **Verificación:** No se atribuye una ejecución del workflow a partir del diff por sí solo.
- **Commit relacionado:** `80d61c8` (`fix(ci): upgrade Flutter SDK in workflow to 3.47.4 for Dart >=3.10.0`)