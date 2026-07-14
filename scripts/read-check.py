#!/usr/bin/env python3
"""Lee un stream RTSP con OpenCV igual que el edge (IPStreamSource) para probar
que el desktop puede "cazar" la cámara de la Pi como fuente de red.

Replica exactamente lo que hace v1/ergosoft-edge/capture: VideoCapture(url, CAP_FFMPEG)
con RTSP sobre TCP. Sale 0 si lee frames reales, 1 si no.

Uso: read-check.py rtsp://host:8554/cam [min_frames]
"""
import os
import sys

# mismas opciones que fija el edge en capture/__init__.py
os.environ.setdefault(
    "OPENCV_FFMPEG_CAPTURE_OPTIONS", "rtsp_transport;tcp|stimeout;5000000"
)
import cv2  # noqa: E402

url = sys.argv[1] if len(sys.argv) > 1 else "rtsp://localhost:8554/cam"
need = int(sys.argv[2]) if len(sys.argv) > 2 else 10

cap = cv2.VideoCapture(url, cv2.CAP_FFMPEG)
got = 0
last = None
for _ in range(120):
    ret, frame = cap.read()
    if ret and frame is not None and frame.size > 0:
        got += 1
        last = frame
        if got >= need:
            break
cap.release()

if got >= need:
    h, w = last.shape[:2]
    print(f"OK: {got} frames leidos, resolucion {w}x{h}")
    sys.exit(0)
print(f"FALLO: solo {got}/{need} frames desde {url}")
sys.exit(1)
