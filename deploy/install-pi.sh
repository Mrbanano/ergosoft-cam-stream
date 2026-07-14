#!/usr/bin/env bash
# Se ejecuta EN la Pi como root (vía `sudo bash install-pi.sh`).
# Instala el binario mediamtx + config + servicio systemd y lo arranca.
# Espera los archivos ya copiados en /tmp (los sube scripts/deploy-pi.sh).
set -euo pipefail

echo "== instalando binario =="
install -m 0755 /tmp/mediamtx /usr/local/bin/mediamtx

echo "== instalando config =="
mkdir -p /usr/local/etc
install -m 0644 /tmp/mediamtx.yml /usr/local/etc/mediamtx.yml

echo "== instalando servicio =="
install -m 0644 /tmp/mediamtx.service /etc/systemd/system/mediamtx.service
systemctl daemon-reload
systemctl enable mediamtx
systemctl restart mediamtx

sleep 2
echo "== estado =="
systemctl is-active mediamtx && echo "mediamtx ACTIVO" || {
  echo "mediamtx NO activo — log:"; journalctl -u mediamtx --no-pager -n 20; exit 1;
}
/usr/local/bin/mediamtx --version 2>/dev/null || true
ss -tlnp 2>/dev/null | grep 8554 && echo "RTSP :8554 en escucha" || echo "aviso: 8554 aun no en escucha (on-demand: levanta al primer cliente)"
