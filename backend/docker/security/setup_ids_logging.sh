#!/usr/bin/env bash
set -euo pipefail

echo "[INFRA-007] Configurando Fail2Ban (IDS), bitácoras de red/acceso y tcpdump"

sudo apt-get update -qq
sudo apt-get install -y fail2ban tcpdump rsyslog

# 1. Habilitar bitácoras de UFW y directorio de logs estructurados de la API
sudo ufw logging medium
sudo mkdir -p /var/log/rodandoando
sudo chown -R 10001:10001 /var/log/rodandoando

# 2. Copiar filtro y jail de Fail2Ban
sudo cp backend/docker/security/rodandoando-api-auth.conf /etc/fail2ban/filter.d/rodandoando-api-auth.conf
sudo cp backend/docker/security/jail.local /etc/fail2ban/jail.local

sudo systemctl enable --now fail2ban
sudo systemctl restart fail2ban
sudo fail2ban-client status
