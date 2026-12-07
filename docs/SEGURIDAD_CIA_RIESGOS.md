# Matriz CIA y riesgos de seguridad

| Riesgo | Confidencialidad | Integridad | Disponibilidad | Mitigación |
|---|---|---|---|---|
| Intercepción de credenciales | Alta | Alta | Media | TLS obligatorio, Tailscale, PKI interna |
| Inyección SQL/NoSQL | Alta | Alta | Media | SQLAlchemy parametrizado, Pydantic y sanitización `$` |
| Robo de credenciales | Alta | Alta | Media | Argon2id, JWT corto, mínimo privilegio y rate limit |
| Alteración de comprobantes | Media | Alta | Baja | SHA-256 y firma Ed25519 |
| Caída del primario | Baja | Alta | Alta | Replicación WAL, standby, respaldos `pg_dump` |
| Ransomware o borrado accidental | Alta | Alta | Alta | Volúmenes, restauración probada y privilegio sin DELETE administrativo |

## Riesgos asociados a IA

- **Alucinación del asistente:** cambios revisados, probados y registrados.
- **Filtración de datos:** prohibido enviar secretos o datos personales a herramientas externas.
- **Dependencias generadas:** instalación sólo tras auditoría y bloqueo de versiones.
- **Contenido falso de documentación:** verificación contra comandos y evidencia de ejecución.

## Evidencia operacional

- TLS: certificados internos y `requireTLS`.
- Red: UFW, Tailscale y aislamiento Docker.
- Detección: Fail2Ban y capturas `tcpdump`.
- Pentesting: OWASP ZAP y Nmap con reportes en `docs/evidencias/`.
