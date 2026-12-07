# RodandoAndo — Plataforma Distribuida de Control y Mantenimiento Vehicular

Sistema integral multiplataforma para la gestión de vehículos, bitácoras personales de mantenimiento, órdenes de servicio en talleres y analítica operativa distribuida por zonas geográficas (Aguascalientes Zona Norte y Zona Sur).

Proyecto Integrador de **7.° semestre** (Ingeniería en Sistemas Computacionales, Plan 2023 — Universidad Autónoma de Aguascalientes), desarrollado de forma conjunta para las materias de:
- Ingeniería de Datos I
- Programación Python
- Programación de Dispositivos Móviles
- Seguridad en Sistemas de Cómputo I

---

## Descripción del sistema

RodandoAndo centraliza la información que normalmente queda dispersa entre conductores y talleres: vehículos, mantenimientos y gastos personales, órdenes de servicio y datos para análisis. La aplicación permite registrar y consultar esa información desde un cliente multiplataforma; el backend aplica autenticación y reglas de acceso, enruta los datos operativos a la región correspondiente y expone indicadores y gráficas.

El sistema atiende la necesidad de conservar el historial de los vehículos, relacionar las órdenes de taller con sus propietarios y disponer de información regional para operación y análisis. Incluye caché local y una cola de bitácoras pendientes para sincronizarlas con la API cuando la conexión esté disponible.

## Arquitectura general

La solución tiene un cliente Flutter, una API REST Python y servicios de datos desplegados mediante Docker Compose:

- **Aplicación Flutter:** una base Dart para Android, web y escritorios compatibles. Presenta flujos distintos para los roles de conductor y taller, consume la API y usa almacenamiento local. En Android y escritorio se emplea SQLite; la sesión y cachés multiplataforma usan `SharedPreferences` (almacenamiento del navegador en web).
- **API REST:** `api_backend_fastapi` (FastAPI) valida y autentica solicitudes, aplica autorización por rol y dirige operaciones a la base regional según `region_id`. Los endpoints de analítica calculan indicadores con Pandas y generan imágenes con Matplotlib; los logs analíticos se consultan en MongoDB.
- **PostgreSQL 16:** `pg_nodo_norte_primary` almacena el fragmento Norte (`region_id = 1`) y `pg_nodo_sur_shard` el fragmento Sur (`region_id = 2`). Las restricciones regionales protegen el aislamiento; las entidades relacionadas se mantienen en el mismo fragmento para resolver consultas locales. El nodo `pg_nodo_replica_standby` recibe replicación física WAL del primario Norte y puede promoverse en los escenarios de recuperación documentados.
- **MongoDB 7.0:** `mongo_analitica` aloja `rodandoando_analytics`, incluida la colección `logs_y_metricas_analiticas`, para logs y documentos analíticos semiestructurados.
- **Infraestructura:** Compose crea los cinco servicios (API, tres instancias PostgreSQL contando la réplica y MongoDB) dentro de la red de contenedores. TLS protege las comunicaciones configuradas; Tailscale/WireGuard permite conectividad privada entre equipos cuando se usa un despliegue distribuido. El [directorio de fragmentos](docs/SHARDING_DIRECTORY.md) describe la distribución regional.

En el análisis académico de CAP, el proyecto presenta PostgreSQL como la capa transaccional que prioriza consistencia e integridad y MongoDB como soporte de disponibilidad para datos analíticos con posible convergencia eventual. Es una descripción de los objetivos y compromisos de diseño; no constituye por sí misma una garantía formal de comportamiento CAP ante cualquier partición.

---

## Tecnologías Utilizadas

| Capa / Componente | Tecnologías |
| :--- | :--- |
| **Frontend multiplataforma** | Flutter, Dart, Material Design, `http`, `geolocator`, `sqflite`, `shared_preferences`, `flutter_local_notifications` |
| **Backend y ciencia de datos** | Python 3.12, FastAPI, Pydantic v2, SQLAlchemy async, `asyncpg`, Motor/PyMongo, `pandas`, `Matplotlib`, Faker |
| **Bases de Datos** | PostgreSQL 16 (`pgcrypto`), MongoDB 7.0 (`$jsonSchema`) |
| **Persistencia local** | SQLite mediante `sqflite`/`sqflite_common_ffi`; `SharedPreferences` en móvil, escritorio y web |
| **Seguridad** | JWT/RBAC, Argon2id, Pydantic, sanitización de consultas NoSQL, TLS, firma Ed25519, `pgcrypto` |
| **Infraestructura y redes** | Docker, Docker Compose, OpenSSL/PKI interna, Tailscale (WireGuard), UFW, Fail2Ban |
| **Calidad y análisis** | Git/GitHub, GitHub Actions, `pytest`, `pytest-cov`, Flutter Test, Ruff, Bandit, `pip-audit`; Trivy, OWASP ZAP y Nmap para actividades de evaluación |

---

## Estructura del Repositorio

```text
rodandoando-platform/
├── backend/
│   ├── app/                     # API REST FastAPI, modelos, servicios, seguridad y analítica
│   ├── docker/
│   │   ├── certs/               # Certificados TLS locales (ca.crt; llaves privadas ignoradas por Git)
│   │   └── init-scripts/        # DDL, roles, triggers, cifrado y esquemas iniciales (Norte, Sur, Mongo)
│   ├── tests/                   # Suite de pruebas unitarias y de integración (pytest)
│   ├── Dockerfile               # Imagen endurecida (no-root) del backend
│   └── requirements.txt         # Dependencias auditadas con pip-audit
├── frontend/
│   ├── lib/                     # Código fuente Flutter (UI adaptativa, servicios API, persistencia local)
│   └── test/                    # Pruebas de widgets y lógica en Flutter
├── docs/                        # Directorio de sharding, riesgos y evidencias
├── DECISIONES_DISENO.md         # Registro de Decisiones de Diseño (ADR)
├── BITACORA_IA.md               # Bitácora de uso de Inteligencia Artificial
├── scripts/                     # Ejecución Flutter, certificados, datos y pruebas operativas
├── docker-compose.yml           # Orquestación de los 5 nodos del ecosistema
└── .env.example                 # Plantilla de variables de entorno (sin secretos reales)
```

---

## Requisitos Previos

- Docker Engine y Docker Compose v2 para ejecutar el stack contenedorizado.
- Flutter SDK **3.47.4**, la versión configurada actualmente en GitHub Actions; Android SDK para Android, un navegador para web y las dependencias nativas de Flutter para compilar Linux o Windows.
- Python **3.12** para ejecutar localmente el backend, las pruebas o el generador fuera de Docker.
- OpenSSL para generar la CA y certificados locales. Tailscale es necesario únicamente para conectividad remota por la red privada.
- Git para clonar el repositorio. La instalación de la CA en Linux puede requerir `sudo` y `libnss3-tools`; en Windows puede requerir permisos de administrador para el almacén del sistema.

---

## Instalación y Configuración Inicial

1. **Clonar el repositorio:**
   ```bash
   git clone https://github.com/AutoCare-Ecosystem/rodandoando-platform.git
   cd rodandoando-platform
   ```

2. **Preparar la configuración local:**
   ```bash
   cp .env.example .env
   ```
   Sustituye todos los valores `CAMBIAR_*` por credenciales y llaves locales válidas. Define `TAILSCALE_IP` solo si el host debe ser accesible por Tailscale y ajusta `CORS_ORIGINS`/`CORS_ORIGIN_REGEX` a los orígenes reales. `.env.example` contiene marcadores, no credenciales listas para producción. No publiques `.env`, contraseñas, tokens, llaves privadas ni certificados privados.

3. **Generar certificados TLS locales:**
   ```bash
   bash backend/docker/postgres-primary/generate_certs.sh
   ```
   El generador escribe la CA y los certificados de servicio bajo `backend/docker/certs/`; su SAN contempla `localhost`, `127.0.0.1` y los nombres de los contenedores. Para acceder mediante un host remoto, utiliza un certificado cuyo SAN coincida con el host configurado en `API_BASE_URL` e instala la CA en el cliente. Los archivos de llave generados son privados y no deben versionarse.

   En Linux, instala la CA en el sistema y Chrome con `./scripts/install_local_ca.sh backend/docker/certs/ca.crt`. En Windows PowerShell, usa `.\scripts\install_local_ca.ps1`; el script selecciona el almacén según los permisos disponibles.

4. **Instalar dependencias del cliente y validar configuración:**
   ```bash
   cd frontend
   flutter pub get
   cd ..
   docker compose config
   ```
   Para desarrollo local del backend fuera de Docker:
   ```bash
   python3.12 -m venv backend/.venv
   source backend/.venv/bin/activate
   pip install -r backend/requirements.txt
   ```

---

## Ejecución del Sistema

### 1. Levantar los servicios

```bash
docker compose up -d --build
docker compose ps
```
El endpoint de salud local es `https://localhost:8000/health`; OpenAPI se sirve en `https://localhost:8000/docs`. Si el cliente no confía aún en la CA, instálala usando el script correspondiente de la tabla siguiente. No desactives la verificación TLS para una entrega o despliegue.

También se puede usar el script de reinicio, que detiene y vuelve a iniciar Compose sin borrar los volúmenes:

```bash
./scripts/restart_stack.sh
```

### 2. Ejecutar el cliente Flutter

Configura un URL de API alcanzable desde la plataforma y cuyo certificado TLS sea confiable:

```bash
export API_BASE_URL="https://HOST_O_IP_DEL_BACKEND:8000"
export ALLOW_INSECURE_LOCAL_TLS=false
./scripts/run_flutter_dev.sh
```
El script detecta dispositivos disponibles y muestra un menú en terminal interactiva. También admite destinos como `linux`, `windows`, `android`, `chrome`, `web` o `web-server`, por ejemplo `./scripts/run_flutter_dev.sh linux`. En Windows PowerShell se puede ejecutar `.\scripts\run_flutter_dev.ps1` después de definir `$env:API_BASE_URL`. Para web, permite en CORS el origen usado y confía la CA en el navegador; el navegador gestiona su propia validación TLS.

Para compilar artefactos, ejecuta desde `frontend/` en un sistema con el toolchain de destino instalado. Linux debe compilarse desde Linux y Windows desde Windows:

```bash
flutter build apk --release --dart-define=API_BASE_URL="$API_BASE_URL"
flutter build web --dart-define=API_BASE_URL="$API_BASE_URL"
flutter build linux --dart-define=API_BASE_URL="$API_BASE_URL"
```

En Windows, el equivalente para escritorio es `flutter build windows --dart-define=API_BASE_URL="$env:API_BASE_URL"`.

### 3. Generar datos sintéticos

`scripts/seed_demo_100k.sh` genera el conjunto predeterminado de 100,000 registros relacionales distribuidos entre Norte y Sur. **Por defecto trunca primero las tablas** para preparar una carga limpia; úsalo solo en un entorno de desarrollo/pruebas y tras respaldar cualquier dato que se quiera conservar.

```bash
./scripts/seed_demo_100k.sh
# Para no truncar antes de insertar, pasa false (la base debe estar preparada):
./scripts/seed_demo_100k.sh false
```

### 4. Pruebas y análisis

```bash
cd frontend
flutter test
flutter analyze
cd ../backend
python -m pytest tests -v --cov=app --cov-fail-under=60
ruff check .
bandit -r app -ll
pip-audit -r requirements.txt
```

## Scripts disponibles

Los scripts de `scripts/` automatizan desarrollo y operaciones de prueba. Revisa sus efectos antes de ejecutarlos y no uses los scripts de failover, partición o limpieza sobre un entorno que contenga datos importantes.

| Script | Función |
| :--- | :--- |
| [`scripts/install_local_ca.sh`](scripts/install_local_ca.sh) | Instala la CA local en el almacén de certificados de Linux y en la base NSS usada por Chrome. Puede instalar `libnss3-tools`; requiere permisos del sistema. |
| [`scripts/install_local_ca.ps1`](scripts/install_local_ca.ps1) | Importa la CA en el almacén de certificados de Windows (del usuario actual o del equipo, según permisos) y comprueba la conectividad HTTPS configurada por el script. |
| [`scripts/restart_stack.sh`](scripts/restart_stack.sh) | Ejecuta `docker compose down --remove-orphans` y vuelve a levantar servicios; espera estados saludables y comprueba `/health`. No elimina volúmenes. |
| [`scripts/seed_demo_100k.sh`](scripts/seed_demo_100k.sh) | Limpia por defecto las tablas relacionales de Norte y Sur, ejecuta el generador Faker y muestra conteos. Acepta `false` como primer argumento para omitir el truncado previo. **Destructivo si se ejecuta con datos que se desean conservar.** |
| [`scripts/run_flutter_dev.sh`](scripts/run_flutter_dev.sh) | Detecta Flutter/dispositivos y lanza la app en un destino elegido o indicado (`linux`, `windows`, `android`, Chrome o servidor web). Acepta `API_BASE_URL`, `ALLOW_INSECURE_LOCAL_TLS`, `WEB_HOST` y `WEB_PORT`. Su valor de desarrollo por defecto permite TLS local inseguro; configura `false` y confía en la CA para uso normal. |
| [`scripts/run_flutter_dev.ps1`](scripts/run_flutter_dev.ps1) | Lanza Flutter en Windows; acepta `FLUTTER_DEVICE`, `API_BASE_URL` y `ALLOW_INSECURE_LOCAL_TLS`. Su valor por defecto de TLS es solo para desarrollo local. |
| [`scripts/ha_replication/00_iniciar_cluster.sh`](scripts/ha_replication/00_iniciar_cluster.sh) | Inicia Compose, espera los servicios y muestra el estado WAL. Acepta `--seed`/`--seed-100k` o `--seed-count N`; sin `--clean`, esas opciones truncan las tablas antes de sembrar. `--clean` elimina volúmenes y reinicia el estado de la infraestructura. Usa ambas opciones solo en pruebas. |
| [`scripts/ha_replication/01_estado_cluster.sh`](scripts/ha_replication/01_estado_cluster.sh) | Muestra estado de contenedores, rol de la réplica y posiciones LSN/estado de replicación PostgreSQL. |
| [`scripts/ha_replication/02_prueba_perdida_y_promocion.sh`](scripts/ha_replication/02_prueba_perdida_y_promocion.sh) | Simula la pérdida del primario Norte, promueve la réplica y reincorpora el primario anterior como nueva réplica. Detiene y reconfigura nodos y volúmenes: **solo para un entorno de pruebas respaldado**. |
| [`scripts/ha_replication/03_prueba_particion_red.sh`](scripts/ha_replication/03_prueba_particion_red.sh) | Desconecta temporalmente la réplica de la red Docker, escribe en el primario, restaura la conexión y comprueba la sincronización. Cambia la topología de red y escribe datos de prueba. |
| [`scripts/ha_replication/04_monitoreo_y_respaldo.sh`](scripts/ha_replication/04_monitoreo_y_respaldo.sh) | Consulta salud, conexiones, replicación y almacenamiento; genera respaldos PostgreSQL/MongoDB en `backups/` y prueba restaurar un registro en una base temporal que luego elimina. Los respaldos pueden contener datos sensibles: resguárdalos fuera del repositorio. |

---

## Documentación Técnica y Trazabilidad

- **Directorio de Fragmentación y Arquitectura CAP:** [`docs/SHARDING_DIRECTORY.md`](docs/SHARDING_DIRECTORY.md)
- **Registro de Decisiones de Diseño (ADR):** [`DECISIONES_DISENO.md`](DECISIONES_DISENO.md)
- **Bitácora de Uso de Inteligencia Artificial:** [`BITACORA_IA.md`](BITACORA_IA.md)

---

## Integrantes y Responsabilidades

### Darely Quezada Guerrero

- **Enfoque principal:** bases de datos distribuidas, seguridad de infraestructura/criptografía y módulos frontend, en coordinación con Erick.
- **Datos y almacenamiento distribuido:** diseño del esquema relacional normalizado de cinco tablas y sus scripts DDL; fragmentación por `region_id`, restricciones y directorio de fragmentos; replicación WAL, failover primario-secundario, consultas colocalizadas y análisis de carga sintética de 100,000 registros. Documenta monitoreo y respaldos PostgreSQL/MongoDB y participa en el análisis académico de consistencia/partición (CP).
- **Ciberseguridad e infraestructura:** matriz CIA, aislamiento de red en Compose, TLS para PostgreSQL/MongoDB, integridad SHA-256 con `pgcrypto`, privilegios mínimos, hardening del host, VPN/Tailscale-WireGuard, túneles SSH, UFW/`iptables`, Fail2Ban y evaluación de herramientas de escaneo como Trivy/Nmap. Mantiene documentación de riesgos de IA y protección de secretos, y considera la LFPDPPP y el Código Penal Federal como marcos de referencia; esto no constituye una certificación legal de cumplimiento. Wazuh se considera dentro del ámbito de monitoreo/defensa y no se presenta aquí como servicio desplegado por Compose.
- **Frontend:** colaboración en la estructura inicial de pantallas y en la integración de geolocalización GPS y permisos Flutter.

### Erick Alejandro Calderón Álvarez

- **Enfoque principal:** Flutter multiplataforma, backend REST, analítica y seguridad de aplicaciones/red.
- **Backend y analítica:** API modular FastAPI, JWT y control de acceso RBAC, validación Pydantic v2, hash de contraseñas Argon2id, límites de solicitudes y protección de entradas; generador Faker de datos sintéticos a escala, procesamiento con Pandas y gráficas Matplotlib. También trabaja en los endpoints y consultas de logs analíticos MongoDB. En el análisis académico, aborda la disponibilidad y consistencia eventual (AP) como trade-off; no se presenta como garantía formal CAP.
- **Ciberseguridad de aplicación y red:** HTTPS/TLS, análisis de tráfico con Wireshark/`tcpdump`, pruebas SAST/DAST y auditoría de dependencias con Bandit, OWASP ZAP y `pip-audit`; colaboración en controles ante abuso automatizado y soporte técnico para endpoints/procesos de datos y derechos ARCO conforme a las reglas del sistema.
- **Frontend:** desarrollo de pantallas responsivas, navegación y consumo autenticado de la API en Android, web y escritorio; pruebas de widgets y trabajo coordinado con Darely en GPS/permisos.

Las responsabilidades reflejan el reparto de trabajo del equipo y pueden solaparse en tareas de integración, revisión y pruebas.