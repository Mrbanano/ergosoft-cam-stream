#!/usr/bin/env bash
# Prueba el stack de streaming EN EL MAC con una fuente sintética (testsrc).
# Valida: mediamtx arranca, el on-demand publica al conectar un cliente, y el
# stream RTSP se consume con ffprobe y con OpenCV (mismo path que el edge).
set -euo pipefail

DIR="$(cd "$(dirname "$0")/.." && pwd)"
MTX_VERSION="v1.19.2"
BIN="$DIR/vendor/mediamtx-darwin-arm64"
URL="rtsp://localhost:8554/cam"
LOG="$DIR/vendor/mediamtx-test.log"

# 1. binario darwin (se baja una vez, queda cacheado en vendor/)
if [ ! -x "$BIN" ]; then
  echo "== descargando mediamtx $MTX_VERSION (darwin arm64) =="
  tmp="$(mktemp -d)"
  curl -sL -o "$tmp/m.tar.gz" \
    "https://github.com/bluenviron/mediamtx/releases/download/${MTX_VERSION}/mediamtx_${MTX_VERSION}_darwin_arm64.tar.gz"
  tar xzf "$tmp/m.tar.gz" -C "$tmp" mediamtx
  mkdir -p "$DIR/vendor"
  mv "$tmp/mediamtx" "$BIN"
  chmod +x "$BIN"
  rm -rf "$tmp"
fi

# 2. arrancar mediamtx con la config de test
echo "== arrancando mediamtx (test) =="
"$BIN" "$DIR/mediamtx.local-test.yml" >"$LOG" 2>&1 &
MPID=$!
cleanup() { kill "$MPID" 2>/dev/null || true; }
trap cleanup EXIT
sleep 3
if ! kill -0 "$MPID" 2>/dev/null; then
  echo "mediamtx no arrancó — log:"; cat "$LOG"; exit 1
fi

# 3. ffprobe (dispara el on-demand; reintenta mientras la fuente publica)
echo "== ffprobe $URL =="
probe_ok=0
for i in 1 2 3 4 5 6; do
  if ffprobe -v error -rtsp_transport tcp -timeout 5000000 \
       -select_streams v:0 -show_entries stream=codec_name,width,height \
       -of default=noprint_wrappers=1 "$URL" 2>/dev/null; then
    probe_ok=1; break
  fi
  echo "  (intento $i, la fuente aun publica...)"; sleep 2
done
[ "$probe_ok" = 1 ] || { echo "ffprobe FALLO — log mediamtx:"; tail -20 "$LOG"; exit 1; }

# 4. lectura con OpenCV (idéntico al edge)
echo "== OpenCV read-check (como el edge) =="
python3 "$DIR/scripts/read-check.py" "$URL" 10

echo ""
echo "✅ TEST LOCAL OK — mediamtx + on-demand + RTSP + consumo OpenCV funcionan."
