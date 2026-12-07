## REGISTRO DE DECISIONES DE DISEÑO

### ADR-01 — Validación transaccional y sellado de integridad criptográfica en PostgreSQL
- **Fecha e integrante:** 2026-11-16 | Darely Quezada Guerrero
- **Contexto:** En el sistema distribuido **RodandoAndo** (fragmentado horizontalmente por `region_id`), es crítico evitar que una orden de taller cruce registros entre distintas regiones geográficas, impedir retrocesos fraudulentos o erróneos en el kilometraje de los vehículos y garantizar que el diagnóstico y costo de cada servicio cuenten con una huella criptográfica verificable.
- **Alternativas descartadas:**
  - *Validar odómetro, región y hash únicamente en el backend FastAPI:* Descartado porque cualquier acceso administrativo, migración o script de prueba sobre PostgreSQL podría omitir las reglas de negocio y dejar registros con `hash_integridad` nulo o alterado.
- **Decisión:** Implementar la validación transaccional y el sellado de integridad directamente en PostgreSQL 16 mediante procedimientos almacenados (`sp_registrar_servicio_taller`, `sp_cerrar_orden_taller`) y disparadores (`trg_actualizar_kilometraje_*`, `trg_auditoria_integridad_servicio`) apoyados en `pgcrypto` (`SHA-256`), complementados con la función analítica `fn_calcular_costo_por_km`.
- **Consecuencias:**
  - *Positivas:* Integridad referencial y criptográfica garantizada a nivel de motor ACID; imposibilidad de insertar órdenes sin sello SHA-256 válido o con retrocesos de odómetro.
  - *Compromisos:* La lógica PL/pgSQL debe mantenerse sincronizada entre los nodos `postgres-norte` y `postgres-sur` ante futuras modificaciones de esquema.
- **Evidencia / Commit:** Issue `#20` — Commit `604f437`

---

### ADR-02 — Almacenamiento semiestructurado con `$jsonSchema` en MongoDB 7.0
- **Fecha e integrante:** 2026-11-16 | Darely Quezada Guerrero
- **Contexto:** Aunque el núcleo transaccional de **RodandoAndo** (usuarios, vehículos, talleres y órdenes) requiere integridad referencial estricta en PostgreSQL 16, los eventos de telemetría, bitácoras de diagnóstico extendido y métricas analíticas presentan estructuras variables según el tipo de evento y requieren inserciones rápidas sin migraciones constantes de columnas.
- **Alternativas descartadas:**
  - *Almacenar los logs como columnas `JSONB` dentro de PostgreSQL:* Descartado para evitar sobrecarga de escritura (*write amplification*) y crecimiento innecesario en los nodos transaccionales replicados por WAL.
  - *Usar MongoDB totalmente sin esquema (*schemaless*):* Descartado porque permitiría insertar documentos sin `region_id` o `fecha_registro`, rompiendo el aislamiento regional y las consultas cronológicas del panel analítico.
- **Decisión:** Delegar los registros semiestructurados a la colección `logs_y_metricas_analiticas` en MongoDB 7.0 (`rodandoando_analytics`), imponiendo un contrato híbrido mediante `$jsonSchema`: metadatos obligatorios tipados (`tipo`, `region_id`, `fecha_registro`) combinados con una carga útil flexible (`contenido_json` de tipo `object`) e indexación compuesta por región, tipo y fecha.
- **Consecuencias:**
  - *Positivas:* Flexibilidad para evolucionar los payloads de telemetría sin tiempo de inactividad, manteniendo garantías mínimas de calidad de datos e indexación eficiente por zona.
  - *Compromisos:* La correlación entre un evento analítico en MongoDB y un vehículo/taller en PostgreSQL se resuelve a nivel de aplicación (FastAPI) mediante sus identificadores lógicos, sin llave foránea física entre motores.
- **Evidencia / Commit:** Issue `#21` — Commit `f2c11c6` (`backend/docker/init-scripts/mongo/01_mongo_init.js`)

---

### ADR-03 — Orquestación de nodos distribuidos y aislamiento de red en Docker Compose
- **Fecha e integrante:** 2026-11-25 | Darely Quezada Guerrero
- **Contexto:** **RodandoAndo** requiere demostrar un esquema de bases de datos distribuido capaz de separar los datos operativos de Aguascalientes Zona Norte (`region_id = 1`) y Zona Sur (`region_id = 2`), contar con tolerancia a fallos mediante lectura en espera (*hot standby*) y aislar la carga analítica no relacional sin comprometer la seguridad de los puertos del host.
- **Alternativas descartadas:**
  - *Unificar Norte y Sur en una sola instancia PostgreSQL con esquemas separados:* Descartado porque no modela el aislamiento físico ni el despliegue independiente de nodos fragmentados por zona geográfica.
  - *Publicar los puertos `5433-5435` y `27017` en `0.0.0.0`:* Descartado por seguridad, evitando que los motores de base de datos queden expuestos en interfaces de red externas del equipo anfitrión.
- **Decisión:** Orquestar mediante `docker-compose.yml` una red privada puente (`rodandoando_net`, subred `172.28.0.0/16` con IPs fijas) integrada por cuatro nodos de datos independientes: `pg_nodo_norte_primary` (PostgreSQL 16 con WAL habilitado), `pg_nodo_sur_shard` (PostgreSQL 16), `pg_nodo_replica_standby` (replicación física vía `pg_basebackup`) y `mongo_analitica` (MongoDB 7.0), vinculando los puertos publicados exclusivamente a la interfaz local `127.0.0.1`.
- **Consecuencias:**
  - *Positivas:* Arranque reproducible en un solo comando, aislamiento de fallos y volúmenes por nodo, replicación física funcional desde el primer encendido y superficie de ataque reducida al enlazar solo `127.0.0.1`.
  - *Compromisos:* Mayor consumo de memoria RAM al ejecutar cuatro instancias simultáneas de motores de base de datos durante las pruebas locales y necesidad de mantener sincronizados los DDL de `postgres-norte` y `postgres-sur`.
- **Evidencia / Commit:** Issue `#16` — Commit `f0c65c7`

---

### ADR-04 — Fragmentación horizontal colocalizada y restricciones `CHECK` por región
- **Fecha e integrante:** 2026-11-25 | Darely Quezada Guerrero
- **Contexto:** Al operar dos instancias independientes de PostgreSQL 16 (`rodandoando_norte` y `rodandoando_sur`), un fallo o desalineación en la lógica de enrutamiento de la aplicación podría provocar que un registro de Zona Sur termine almacenado en el nodo Norte (o viceversa), rompiendo la integridad de la fragmentación horizontal.
- **Alternativas descartadas:**
  - *Confiar el enrutamiento exclusivamente al código de FastAPI sin restricciones en PostgreSQL:* Descartado por riesgo de corrupción silenciosa entre fragmentos ante inserciones manuales, scripts de migración o bugs en endpoints.
  - *Particionamiento declarativo (`PARTITION BY LIST`) dentro de una sola instancia:* Descartado porque el objetivo arquitectónico requiere nodos físicos separados en contenedores independientes con aislamiento de fallos y réplica WAL dedicada.
- **Decisión:** Implementar fragmentación horizontal colocalizada usando `region_id` (`1` = Norte, `2` = Sur) y `shard_key = SHA256(region_id + ":" + id_usuario)` como criterio de asignación, respaldada a nivel de base de datos mediante restricciones explícitas `CHECK (region_id = 1)` en `pg_nodo_norte_primary` y `CHECK (region_id = 2)` en `pg_nodo_sur_shard` sobre las 5 entidades del modelo, documentadas en `docs/SHARDING_DIRECTORY.md`.
- **Consecuencias:**
  - *Positivas:* Garantía estricta de aislamiento regional respaldada por el motor SQL, consultas `JOIN` locales dentro de cada nodo gracias a la colocalización de entidades por `region_id`, y trazabilidad clara de la arquitectura en `docs/SHARDING_DIRECTORY.md`.
  - *Compromisos:* Las consultas globales que abarquen ambas zonas (reportes consolidados de Aguascalientes) requieren agregación en la capa de aplicación o consulta hacia el nodo analítico MongoDB; asimismo, cambiar a un usuario de zona implica migrar explícitamente sus registros entre fragmentos.
- **Evidencia / Commit:** Issue `#11` — Commit `a03a5dc` (`docs/SHARDING_DIRECTORY.md`, `backend/docker/init-scripts/postgres-norte/01_init.sql`, `backend/docker/init-scripts/postgres-sur/01_init.sql`)

---

### ADR-05 — Separación de roles de mínimo privilegio y vistas de enmascaramiento LFPDPPP
- **Fecha e integrante:** 2026-12-02 | Darely Quezada Guerrero
- **Contexto:** Inicialmente, tanto la API REST (`api_backend_fastapi`) como el nodo de replicación (`pg_nodo_replica_standby`) se conectaban a PostgreSQL utilizando el superusuario administrativo (`POSTGRES_USER`), lo que implicaba un riesgo crítico de escalamiento de privilegios y destrucción de esquema ante una eventual vulnerabilidad en la capa de aplicación, además de exponer identificadores personales (correo, VIN y teléfono) en consultas analíticas.
- **Decisión:**
  1. Separar las identidades de acceso en tres roles: `rodando_admin` (propietario y administración DDL), `rodando_app` (restringido exclusivamente a `SELECT, INSERT, UPDATE` sobre las 5 tablas operativas y `EXECUTE` sobre procedimientos/funciones de negocio, sin `DELETE`, `DROP` ni `SUPERUSER`) y `replicator` (exclusivo para streaming replication WAL).
  2. Revocar los privilegios heredados por defecto del rol `PUBLIC` en la base de datos y el esquema `public`.
  3. Implementar las vistas `vw_analitica_vehiculos_enmascarada` y `vw_reporte_servicios_enmascarada` para ocultar parcialmente datos personales conforme al principio de proporcionalidad de la LFPDPPP.
- **Consecuencias:**
  - *Positivas:* Mitiga el impacto de inyecciones SQL o compromisos en la API (impidiendo borrados físicos o alteración de tablas) y protege la privacidad en módulos de reporte/analítica sin modificar el esquema base de 5 tablas ni afectar el enrutamiento regional (`region_id`).
  - *Compromisos:* Cualquier nueva tabla, secuencia o rutina PL/pgSQL que se agregue en el futuro requerirá un `GRANT` explícito hacia `rodando_app`, y las solicitudes de cancelación física de datos (derechos ARCO) deberán ejecutarse mediante procedimientos controlados o administración autorizada.
- **Evidencia / Commit:** Issue `#34` — Commit `8b92c02`

---

### ADR-06 — Cifrado simétrico AES-256 en reposo y firma digital asimétrica Ed25519
- **Fecha e integrante:** 2026-12-03 | Darely Quezada Guerrero
- **Contexto:** Los datos de contacto de los talleres (`telefono`) se almacenaban en texto claro en PostgreSQL y en los registros WAL de replicación, y los comprobantes de órdenes de servicio (`servicio_taller`) únicamente contaban con un resumen SHA-256 sin mecanismo de firma asimétrica que permitiera a terceros verificar su autenticidad y no repudio.
- **Decisión:**
  1. Implementar cifrado simétrico transparente a nivel de base de datos mediante `pgcrypto` (`pgp_sym_encrypt` con AES-256) y el trigger `trg_cifrar_telefono_taller` sobre la columna `telefono_cifrado BYTEA`, restringiendo el descifrado a la función `fn_descifrar_telefono_taller` con llave inyectada por entorno (`DB_SYMMETRIC_KEY`).
  2. Adoptar firma digital asimétrica con curva elíptica **Ed25519** (`cryptography`) en FastAPI sobre payloads JSON canonicalizados de forma determinista, exponiendo la llave pública PEM (`GET /talleres/crypto/llave-publica`) y los endpoints de emisión y verificación de certificados de servicio.
  3. Configurar una llave privada efímera de respaldo en `Settings` cuando no exista `SIGNING_PRIVATE_KEY_PEM` en entorno para garantizar la ejecución aislada de `pytest` en CI sin exponer llaves privadas en el repositorio.
- **Consecuencias:**
  - *Positivas:* Protege la confidencialidad de datos personales en reposo y replicación conforme a la LFPDPPP, asegura la integridad y autenticidad verificable de cada certificado de servicio frente a manipulaciones, y mantiene compatibilidad con el rol de mínimo privilegio `rodando_app` y el pipeline de CI.
  - *Compromisos:* Introduce una sobrecarga computacional mínima en las operaciones `INSERT/UPDATE` de `taller` por el cifrado simétrico, y requiere resguardar y rotar de forma controlada `DB_SYMMETRIC_KEY` y `SIGNING_PRIVATE_KEY_PEM` en el archivo `.env` de despliegue.
- **Evidencia / Commit:** Issue `#42` — Commit `422ecea`

---

### ADR-07 — PKI interna y cifrado TLS 1.2/1.3 obligatorio en tránsito
- **Fecha e integrante:** 2026-12-04 | Darely Quezada Guerrero
- **Contexto:** El tráfico interno entre `api_backend_fastapi`, los nodos PostgreSQL (Norte, Sur y Réplica WAL) y `mongo_analitica`, así como el acceso externo a la API REST, viajaba sin cifrado en tránsito, exponiendo credenciales, tokens JWT y consultas a ataques de intercepción (*MitM*) dentro o fuera de la red de contenedores (riesgo `R-01` de la matriz CIA).
- **Decisión:**
  1. Generar una PKI interna automatizada (`generate_certs.sh`) con soporte SAN para todos los nombres de host de `rodandoando_net` y `localhost`, manteniendo las llaves privadas fuera del repositorio.
  2. Configurar PostgreSQL (`pg_hba.conf` con `hostnossl reject` y `hostssl`), MongoDB (`--tlsMode requireTLS`) y Uvicorn (`HTTPS`) para exigir cifrado TLS 1.2/1.3 en todas las comunicaciones de red.
  3. Mantener la compatibilidad con el pipeline de CI (`pytest`) mediante el soporte condicional de `tlsCAFile` cuando se activa TLS en entorno.
- **Consecuencias:**
  - *Positivas:* Elimina el tráfico en texto claro en toda la arquitectura distribuida (API, shards regionales, replicación WAL y nodo analítico), cumpliendo con el control `R-01` y los requisitos de seguridad de la LFPDPPP.
  - *Compromisos:* Requiere ejecutar `generate_certs.sh` una vez al desplegar un entorno nuevo desde cero y distribuir `ca.crt` a los clientes que validen el certificado autofirmado.
- **Evidencia / Commit:** Issue `#32` — Commit `94a4665`

---

### ADR-08 — Endurecimiento de contenedores, firewall UFW y malla cifrada Tailscale (WireGuard)
- **Fecha e integrante:** Sin fecha explícita en el registro original | Darely Quezada Guerrero
- **Contexto:** La arquitectura distribuida de RodandoAndo requiere comunicar nodos regionales y exponer la API REST de forma segura sin abrir puertos de base de datos ni de administración a internet pública, mitigando riesgos de escalamiento de privilegios en contenedores.
- **Alternativas descartadas:**
  - *Exponer puertos en `0.0.0.0` con reglas manuales de `iptables` y túneles SSH inversos persistentes.*
- **Decisión:** Aislar los contenedores en red bridge interna (`172.28.0.0/16`), endurecer el runtime Docker sin `root`, gestionar el perímetro con `UFW` y enlazar los nodos mediante una red mallada cifrada con WireGuard (`Tailscale`) + SSH con llaves Ed25519.
- **Consecuencias:**
  - *Positivas:* `UFW` simplifica la auditoría de reglas de denegación por defecto sin interferir con las cadenas `DOCKER-USER`, el usuario `10001` con `cap_drop: [ALL]` y `read_only: true` elimina vectores de escape de contenedor, y `Tailscale` (WireGuard) proporciona cifrado extremo a extremo con atravesamiento NAT automático entre los equipos de ambos integrantes sin abrir puertos en los routers domésticos.
  - *Compromisos:* No especificados en el registro original.
- **Evidencia / Commit:** Issue `#35` — Commit `65aca54`

---

### ADR-09 — Bitácoras persistentes, IDS Fail2Ban y análisis de tráfico con `tcpdump` / Wireshark
- **Fecha e integrante:** Sin fecha explícita en el registro original | Darely Quezada Guerrero
- **Contexto:** Para proteger los nodos expuestos en la red privada y los endpoints de autenticación contra ataques automatizados de fuerza bruta (*credential stuffing*) y verificar el cumplimiento del cifrado en tránsito exigido en la matriz de riesgos, se requería visibilidad de eventos en tiempo real y respuesta automática ante intentos maliciosos.
- **Alternativas descartadas:**
  - *Limitarse únicamente a los logs estándar de Docker (`docker compose logs`) y al rate limiting en memoria de FastAPI (`slowapi`).*
- **Decisión:** Combinar bitácoras persistentes en host (`ufw.log`, `journald`/`sshd` y logs estructurados de la API) con un IDS a nivel de red/host (`Fail2Ban`) e inspección de paquetes mediante `tcpdump` / `Wireshark`.
- **Consecuencias:**
  - *Positivas:* Mientras `slowapi` mitiga ráfagas a nivel de aplicación, `Fail2Ban` bloquea directamente a nivel de firewall/red las direcciones IP reincidentes tanto en `sshd` como en `/auth/login`, y las capturas `.pcap` con `tcpdump` permiten auditar empíricamente que el tráfico HTTPS viaja cifrado de extremo a extremo.
  - *Compromisos:* No especificados en el registro original.
- **Evidencia / Commit:** Issue `#36` — Commit `1a9399a`

---

### ADR-10 — Remediación de vulnerabilidades, hardening de imagen y cabeceras HTTP defensivas
- **Fecha e integrante:** 2026-12-05 | Darely Quezada Guerrero
- **Contexto:** Durante la auditoría de seguridad y hackeo ético (`[INFRA-008]`) sobre el stack de RodandoAndo, se identificaron 13 vulnerabilidades conocidas en dependencias Python (`cryptography` 41.0.7 y `pytest` 8.0.2 mediante `pip-audit`), alertas de nivel medio/bajo por ausencia de cabeceras HTTP defensivas en OWASP ZAP y superficie de paquetes base en la imagen Docker del backend.
- **Alternativas descartadas:**
  - *Mantener las versiones fijadas originalmente en `requirements.txt` y documentar los CVE como riesgos aceptados:* Descartada por existir actualizaciones compatibles dentro del mismo rango de API y porque los lineamientos exigen corregir y evidenciar un re-escaneo limpio.
  - *Aplicar una política `Content-Security-Policy` única y estricta a todas las rutas de FastAPI por igual:* Descartada porque bloqueaba los recursos estáticos de Swagger UI (`/docs`), optando por aplicar cabeceras defensivas globales diferenciando las rutas de documentación de los endpoints REST.
- **Decisión:** Actualizar las dependencias vulnerables en `backend/requirements.txt`, endurecer la construcción del contenedor en `backend/Dockerfile` e implementar middleware de cabeceras HTTP de seguridad en `backend/app/main.py`, validando cada cambio con re-escaneos de `pip-audit`, Trivy, OWASP ZAP, Nmap y `pytest`.
- **Consecuencias:**
  - *Positivas:* Elimina el 100 % de los CVE conocidos en dependencias Python (`0` vulnerabilidades en `pip-audit`) y vulnerabilidades críticas/altas en la imagen Docker, reduce los hallazgos DAST en OWASP ZAP sin romper la funcionalidad de la API ni la suite de pruebas unitarias, y cumple con los requisitos de seguridad ofensiva/defensiva del proyecto.
  - *Compromisos:* No especificados en el registro original.
- **Evidencia / Commit:** Issue `#37` — Commit `f5279d6`(`docs/evidencias`)

### ADR-11 — Monitoreo, respaldos y recuperación puntual en clúster replicado y analítico
- **Fecha e integrante:** 2026-12-06 | Darely Quezada Guerrero
- **Contexto:** Para cumplir con el requerimiento IV.a.6 de Ingeniería de Datos I en **RodandoAndo**, se requería un flujo reproducible que uniera observación operativa del clúster (PostgreSQL fragmentado/replicado y MongoDB analítico) con respaldos consistentes y pruebas verificables de recuperación ante borrado o alteración de datos.
- **Alternativas descartadas:**
  - *Ejecutar comandos de monitoreo y respaldo de forma manual y aislada en cada ejecución:* Descartada por ser propensa a omisiones, inconsistencias de marca de tiempo o falta de limpieza de bases temporales de prueba.
  - *Probar únicamente la restauración completa de la base sin alterar ni eliminar un registro puntual:* Descartada porque comprobar la recuperación específica de un registro modificado y borrado demuestra con mayor claridad la utilidad operativa del respaldo ante errores de datos.
  - *Reinsertar el registro histórico dejando activo el trigger `fn_trg_actualizar_kilometraje()` sobre la base de prueba:* Descartada porque el trigger rechaza inserciones históricas cuyo kilometraje es menor al odómetro actual del vehículo, impidiendo completar la prueba de restauración puntual.
- **Decisión:** Consolidar monitoreo de salud/conexiones/replicación, crecimiento de almacenamiento, respaldos lógicos/físicos (`pg_dump -Fc`, `pg_basebackup --checkpoint=fast`, `mongodump --archive --gzip`) y pruebas de recuperación (incluida la recuperación de un registro alterado/eliminado en `bitacora_personal` sobre una base temporal deshabilitando temporalmente los triggers durante la reinserción) dentro de `scripts/ha_replication/04_monitoreo_y_respaldo.sh`.
- **Consecuencias:**
  - *Positivas:* Proporciona un procedimiento repetible, auditable y seguro (con limpieza automática de bases temporales y uso de variables de entorno sin exponer secretos) que respalda el reporte técnico y la defensa del proyecto.
  - *Compromisos:* Depende de la disponibilidad del clúster en ejecución (`docker compose`) y de variables/certificados TLS configurados en el entorno para ejecutar respaldos y pruebas de restauración completos.
- **Evidencia / Commit:** Issue `#58` — Commit `9bffbe6` (`scripts/ha_replication/04_monitoreo_y_respaldo.sh`, `backups/YYYYMMDD_HHMMSS/`)

### ADR-12 — Certificados TLS con CA interna y SAN en Tailscale para la demo multiplataforma
- **Fecha e integrante:** 2026-12-05 | Darely Quezada Guerrero
- **Contexto:** La aplicación Flutter debe comunicarse por HTTPS con `api_backend_fastapi` (`https://100.86.133.113:8000` o `https://darely-thinkpad-e14.tailfffa10.ts.net:8000`) sobre la red privada de Tailscale para pruebas y demostraciones multiplataforma (Linux y Windows) sin depender de una CA pública.
- **Alternativas consideradas:**
  - *Emitir certificados de Let's Encrypt mediante `tailscale cert` para evitar instalar una CA local en los equipos clientes:* Descartada porque la cuenta actual no soporta la emisión automática (`500 Internal Server Error`).
  - *Usar `--dart-define=ALLOW_INSECURE_LOCAL_TLS=true` como configuración habitual en los clientes:* Descartada para entregas y validación estricta, limitándola únicamente a un bypass temporal de desarrollo cuando un equipo aún no tiene instalada `ca.crt`.
- **Decisión:** Conservar la CA interna (`ca.crt`) y los certificados de `./backend/docker/certs` con SAN para `100.86.133.113` y `darely-thinkpad-e14.tailfffa10.ts.net` en `docker-compose.yml` (retirando el montaje de `/certs/tailscale`), instalar `ca.crt` en los equipos donde se valide TLS de forma estricta (`ALLOW_INSECURE_LOCAL_TLS=false`) y restringir `ALLOW_INSECURE_LOCAL_TLS=true` a pruebas puntuales de desarrollo.
- **Consecuencias:**
  - *Positivas:* Cumple con el cifrado en tránsito mediante TLS en la red privada del proyecto, evita depender de un servicio de emisión no soportado por la cuenta y mantiene la verificación estricta de certificados en los escenarios formales mientras ofrece una vía controlada para pruebas locales documentadas.
  - *Compromisos:* Requiere instalar `ca.crt` en los equipos cliente (Linux/Windows) para mantener `ALLOW_INSECURE_LOCAL_TLS=false` sin advertencias ni bypasses en las demostraciones formales.
- **Evidencia / Commit:** PR `#54` — Commit `f5279d6` (`./backend/docker/certs`, `docker-compose.yml`, scripts de demo Flutter/CA)

---

### ADR-13 — Excepciones, sanitización NoSQL, persistencia local y controles de CI
- **Fecha e integrante:** 2026-12-06 | `darelyquezada` (autor indicado por Git)
- **Contexto:** El commit agrupa cambios de manejo de errores de dominio, validación de payloads MongoDB, persistencia/sincronización local en Flutter y controles automatizados para el backend y frontend.
- **Alternativas:** No especificadas en el mensaje del commit ni en la evidencia revisada.
- **Decisión:** Incorporar excepciones de dominio compartidas para errores de API, un sanitizador recursivo para claves MongoDB, caché/cola SQLite para bitácoras pendientes y pasos de CI para Ruff, Bandit, `pip-audit`, pruebas con umbral de cobertura, generación sintética y validaciones Flutter.
- **Consecuencias:**
  - *Positivas:* Los errores de dominio tienen códigos HTTP asociados; los operadores MongoDB no permitidos se rechazan; los registros pendientes pueden persistirse y sincronizarse mediante la API; CI tiene verificaciones automatizadas configuradas.
  - *Compromisos:* No documentados en el mensaje del commit ni en la evidencia revisada.
- **Evidencia / Commit:** `d9bf16e` (`feat(platform): add custom exceptions, NoSQL sanitizer, SQLite persistence and CI checks (#56) [IA: asistido]`)

---

### ADR-14 — Ocultar vehículos inactivos sin eliminar su historial
- **Fecha e integrante:** 2026-12-06 | `Erick Calderon` (autor indicado por Git)
- **Contexto:** El flujo de baja lógica debe diferenciar los vehículos activos que aparecen en la interfaz de los registros históricos asociados al vehículo.
- **Alternativas:** No especificadas en el mensaje del commit ni en la evidencia revisada.
- **Decisión:** Filtrar los vehículos inactivos en los listados del backend y de los repositorios cliente, manteniendo el registro de baja lógica y el historial de mantenimiento.
- **Consecuencias:**
  - *Positivas:* Los vehículos dados de baja dejan de aparecer en los listados activos, mientras el historial se conserva en la base de datos.
  - *Compromisos:* No documentados en el mensaje del commit ni en la evidencia revisada.
- **Evidencia / Commit:** `aadf7ba` (`fix(platform): hide deactivated vehicles from UI while keeping DB history`)

---

### ADR-15 — Registro de vehículos desde el flujo de taller
- **Fecha e integrante:** 2026-12-06 | `Erick Calderon` (autor indicado por Git)
- **Contexto:** El flujo de órdenes de taller requiere poder seleccionar vehículos existentes y contar con una ruta de alta cuando la lista de vehículos disponibles está vacía.
- **Alternativas:** No especificadas en el mensaje del commit ni en la evidencia revisada.
- **Decisión:** Agregar el formulario para registrar vehículos desde la vista del taller y reutilizarlo desde el flujo de alta de órdenes. Presentar los formularios en diálogo en pantallas anchas y en hoja inferior en pantallas pequeñas; refrescar la vista al cambiar el estado del controlador.
- **Consecuencias:**
  - *Positivas:* El usuario de taller puede registrar un vehículo desde el área de vehículos o continuar con el alta desde el formulario de orden; la presentación del formulario se adapta al ancho disponible.
  - *Compromisos:* No documentados en el mensaje del commit ni en la evidencia revisada.
- **Evidencia / Commit:** `9557918` (`fix(platform): allow workshop vehicle registration and optimize TALLER loading`)

---

### ADR-16 — Enriquecimiento de respuestas con datos de propietario, vehículo y taller
- **Fecha e integrante:** 2026-12-06 | `Erick Calderon` (autor indicado por Git)
- **Contexto:** Las vistas de vehículos y órdenes de servicio necesitan mostrar datos descriptivos asociados, además de los identificadores de las entidades.
- **Alternativas:** No especificadas en el mensaje del commit ni en la evidencia revisada.
- **Decisión:** Ampliar los esquemas y endpoints para incluir metadatos relacionados de propietario, vehículo y taller, y propagar los datos de propietario capturados por Flutter al endpoint de registro de vehículos.
- **Consecuencias:**
  - *Positivas:* Las respuestas pueden incluir nombre y correo del propietario, marca/modelo/año y VIN del vehículo, y nombre y dirección del taller para la visualización de vehículos y servicios.
  - *Compromisos:* No documentados en el mensaje del commit ni en la evidencia revisada.
- **Evidencia / Commit:** `f923d76` (`fix(platform): enrich owner, vehicle and workshop metadata on services and vehicles`)

---

### ADR-17 — Bases SQLite independientes para pruebas paralelas
- **Fecha e integrante:** 2026-12-06 | `Erick Calderon` (autor indicado por Git)
- **Contexto:** Las pruebas de Flutter que usan SQLite necesitan controlar la ruta de su base local para separar las instancias de prueba del archivo persistente de la aplicación.
- **Alternativas:** No especificadas en el mensaje del commit ni en la evidencia revisada.
- **Decisión:** Permitir inyectar una ruta a `LocalDatabaseService`; mantener la base persistente por defecto y permitir que las pruebas usen `inMemoryDatabasePath` para abrir instancias en memoria.
- **Consecuencias:**
  - *Positivas:* Las pruebas pueden aislar sus datos de SQLite entre ejecuciones y no necesitan usar la ruta persistente normal de la aplicación.
  - *Compromisos:* No documentados en el mensaje del commit ni en la evidencia revisada.
- **Evidencia / Commit:** `0188641` (`fix(ci): isolate SQLite database instances in parallel Flutter tests`)
