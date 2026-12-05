#!/usr/bin/env bash
set -euo pipefail

echo "[INFRA-006] Hardening Linux Host, UFW, SSH (Ed25519) y Tailscale"

# 1. Instalar herramientas de seguridad y red privada si no están presentes
sudo apt-get update -qq
sudo apt-get install -y ufw openssh-server curl

# 2. Instalar Tailscale (WireGuard mesh VPN) si no está presente
if ! command -v tailscale >/dev/null 2>&1; then
  curl -fsSL https://tailscale.com/install.sh | sh
fi

# 3. Configurar Firewall UFW con denegación entrante por defecto
sudo ufw --force reset
sudo ufw default deny incoming
sudo ufw default allow outgoing

# Permitir SSH únicamente desde la subred privada de Tailscale (100.64.0.0/10) y red local
sudo ufw allow in on tailscale0 to any port 22 proto tcp comment 'SSH solo via Tailscale VPN'
sudo ufw allow from 192.168.0.0/16 to any port 22 proto tcp comment 'SSH administracion LAN'

# Permitir tráfico interno y servicios de contenedores únicamente en la interfaz cifrada Tailscale
sudo ufw allow in on tailscale0 comment 'Trafico cifrado Tailscale entre nodos'
sudo ufw allow in on tailscale0 to any port 8000 proto tcp comment 'API FastAPI HTTPS solo via Tailscale VPN'

# Activar UFW
sudo ufw --force enable
sudo ufw status verbose

# 4. Endurecimiento del demonio SSH (autenticación exclusiva por llave pública)
sudo mkdir -p /run/sshd && sudo chmod 0755 /run/sshd
sudo mkdir -p /etc/ssh/sshd_config.d
sudo tee /etc/ssh/sshd_config.d/99-rodandoando-hardening.conf > /dev/null <<'EOF'
PermitRootLogin no
PasswordAuthentication no
PubkeyAuthentication yes
PermitEmptyPasswords no
ChallengeResponseAuthentication no
X11Forwarding no
MaxAuthTries 3
ClientAliveInterval 300
ClientAliveCountMax 2
EOF

sudo sshd -t && sudo systemctl enable --now ssh && sudo systemctl restart ssh

echo "Hardening UFW, SSH y Tailscale aplicado correctamente"