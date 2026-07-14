#!/usr/bin/env bash
# Despliega el stack a la Raspberry Pi. Resiliente a WiFi flaky: transfiere el
# binario comprimido con rsync REANUDABLE (--partial --append-verify), que retoma
# lo ya transferido tras cada caída del enlace en vez de empezar de cero.
#
# Uso:
#   PI_PASS=xxxx scripts/deploy-pi.sh [usuario@ip]
# Default host: mrbanano@192.168.1.130. Contraseña por env PI_PASS. Requiere
# sshpass y rsync (ambos lados). Consejo: usa ethernet en la Pi si el WiFi cae.
set -euo pipefail

HOST="${1:-mrbanano@192.168.1.130}"
: "${PI_PASS:?exporta PI_PASS con la contraseña SSH de la Pi}"
DIR="$(cd "$(dirname "$0")/.." && pwd)"
BIN="$DIR/vendor/mediamtx-linux-arm64"
GZ="$DIR/vendor/mediamtx-linux-arm64.gz"

[ -x "$BIN" ] || { echo "falta $BIN"; exit 1; }
[ -f "$GZ" ] || gzip -kf "$BIN"

SSHBASE=(-o StrictHostKeyChecking=no -o ConnectTimeout=12 -o ServerAliveInterval=5 -o ServerAliveCountMax=3)
RSH="sshpass -p $PI_PASS ssh ${SSHBASE[*]}"
ssh_pi() { sshpass -p "$PI_PASS" ssh "${SSHBASE[@]}" "$HOST" "$@"; }

# rsync reanudable con reintentos: cada intento retoma el archivo parcial.
rsync_resume() {
  local src="$1" dst="$2"
  for i in $(seq 1 20); do
    if rsync -h --partial --append-verify --inplace --timeout=25 \
         -e "$RSH" "$src" "$HOST:$dst"; then
      echo "  ✓ $(basename "$src") transferido"; return 0
    fi
    echo "  … enlace cayó (intento $i/20); reintenta y retoma lo avanzado"; sleep 5
  done
  echo "rsync agotó reintentos: $src"; return 1
}

echo "== transfiriendo binario comprimido (reanudable) =="
rsync_resume "$GZ"                        /tmp/mediamtx.gz
echo "== transfiriendo config/servicio/instalador =="
rsync_resume "$DIR/mediamtx.yml"          /tmp/mediamtx.yml
rsync_resume "$DIR/deploy/mediamtx.service" /tmp/mediamtx.service
rsync_resume "$DIR/deploy/install-pi.sh"  /tmp/install-pi.sh

echo "== descomprimiendo e instalando en la Pi =="
for i in $(seq 1 10); do
  if ssh_pi "gunzip -f /tmp/mediamtx.gz && echo '$PI_PASS' | sudo -S -v && sudo bash /tmp/install-pi.sh"; then
    echo ""; echo "✅ DESPLEGADO. Stream: rtsp://${HOST#*@}:8554/cam"; exit 0
  fi
  echo "  … install reintento $i/10 (enlace)"; sleep 5
done
echo "no pude ejecutar el install remoto"; exit 1
