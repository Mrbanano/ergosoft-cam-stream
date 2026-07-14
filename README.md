# ergosoft-cam-stream

Nodo de **cámara de red** para Ergosoft. Una Raspberry Pi con Pi Camera capta y
**emite el video por RTSP**; no hace visión. El pipeline de Ergosoft corre en el
**cliente nativo (desktop)**, que consume este stream como si fuera una cámara web
de red. Pensado para hardware débil (Pi 3B / Zero 2): la Pi solo captura + codifica
con su **encoder H.264 por hardware**, la visión pesada la hace el desktop.

```
Pi (Cam v2.1/IMX219) ──rpicam-vid H.264──▶ mediamtx RTSP :8554 ──LAN──▶ Desktop
                                                                        └ edge (IPStreamSource)
                                                                          → visión → cloud
```

## Por qué existe

La idea original era correr el edge completo en la Pi, pero el hardware objetivo
resultó ser una **Raspberry Pi 3 Model B (1 GB RAM)**, insuficiente para el pipeline
ONNX (detección + pose + cara). Solución: la Pi solo hace streaming y el desktop la
"caza como webcam". Encaja sin tocar el edge, que ya consume `rtsp://` vía
`IPStreamSource` (`v1/ergosoft-edge/src/edge/capture/__init__.py`).

Contexto y diagnóstico completo: `../docs/edge-en-raspberry-pi-plan.md`.

## Estructura

| Ruta | Qué es |
| --- | --- |
| `mediamtx.yml` | Config de **producción** (Pi): `rpicam-vid \| ffmpeg` → RTSP, on-demand |
| `mediamtx.local-test.yml` | Config de **test** (Mac): fuente sintética `testsrc`, mismo relay |
| `deploy/mediamtx.service` | Unit systemd (arranca en boot, `Restart=always`) |
| `deploy/install-pi.sh` | Instalador que corre **en la Pi** (binario + config + servicio) |
| `scripts/test-local.sh` | Prueba el stack en el Mac (ffprobe + OpenCV) sin cámara real |
| `scripts/deploy-pi.sh` | Copia e instala en la Pi (resiliente a red flaky) |
| `scripts/read-check.py` | Lee el RTSP con OpenCV igual que el edge |
| `vendor/` | Binarios mediamtx cacheados (gitignored) |

## Cómo se consume desde el desktop

En el cliente nativo, la fuente de la cámara pasa a ser el stream de la Pi:

```
EDGE_VIDEO_SOURCES=rtsp://192.168.1.130:8554/cam
```

o añadiéndola en la pantalla **Fuentes** como spec `rtsp://192.168.1.130:8554/cam`.
No hay cambios de arquitectura en el desktop: sigue lanzando su edge local; solo
cambia la *spec* de la fuente. El edge reconecta solo si el stream se cae.

## Uso

**Probar local (sin Pi):**
```bash
scripts/test-local.sh
```

**Desplegar a la Pi (push por red, requiere WiFi estable):**
```bash
PI_PASS=**** scripts/deploy-pi.sh mrbanano@192.168.1.130
```

**Desplegar a la Pi (pull desde GitHub, reanudable — mejor con red mala).**
Correr ESTO en la Pi (por SSH o con teclado/monitor):
```bash
cd /tmp && curl -C - -L --retry 30 --retry-delay 3 -o cs.tgz \
  https://github.com/Mrbanano/ergosoft-cam-stream/releases/download/v0.1.0/cam-stream-deploy.tgz \
  && tar xzf cs.tgz && sudo bash install-pi.sh
```
`curl -C -` retoma la descarga tras cada corte del enlace hasta completar el bundle.

**Verificar el stream de la Pi desde el Mac:**
```bash
ffprobe rtsp://192.168.1.130:8554/cam
python3 scripts/read-check.py rtsp://192.168.1.130:8554/cam
```

## Requisitos en la Pi

- Raspberry Pi OS (probado en Debian 13 trixie, libcamera) con la cámara detectada
  (`rpicam-hello --list-cameras` lista el sensor). Ver el plan para el fix del flex
  si aparece `imx219 ... -EREMOTEIO`.
- `ffmpeg` y `rpicam-apps` (`rpicam-vid`) — vienen en Raspberry Pi OS.
- El usuario del servicio en el grupo `video`.

Parámetros de captura (resolución/fps/bitrate) en `mediamtx.yml` → `runOnDemand`.
Default: 1280×720 @ 15 fps, 2.5 Mbps (equilibrio latencia/ancho de banda en WiFi).
