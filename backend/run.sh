#!/usr/bin/env bash
# Arranca el servicio web de Huellas.
#
# Escucha en 0.0.0.0 (todas las interfaces de red) y no sólo en 127.0.0.1, para
# que el iPhone lo alcance por Wi-Fi en http://<IP-de-la-Mac>:8000.
#
# Uso (desde cualquier carpeta):   backend/run.sh
# Recarga automática al editar:    backend/run.sh --reload
# Otro puerto:                     PUERTO=8001 backend/run.sh
# Otro entorno virtual:            HUELLAS_VENV=/ruta/al/venv backend/run.sh
set -euo pipefail

cd "$(dirname "$0")"
VENV="${HUELLAS_VENV:-$HOME/.venvs/huellas-backend}"
PUERTO="${PUERTO:-8000}"
# La IP de Wi-Fi suele estar en en0; en algunas Mac, en en1.
IP_MAC="$(ipconfig getifaddr en0 2>/dev/null || ipconfig getifaddr en1 2>/dev/null || echo '<IP-de-la-Mac>')"

echo "Huellas API"
echo "  Simulador:       http://127.0.0.1:${PUERTO}"
echo "  iPhone (Wi-Fi):  http://${IP_MAC}:${PUERTO}"
echo "  Documentación:   http://127.0.0.1:${PUERTO}/docs"
echo

exec "$VENV/bin/python" -m uvicorn app.main:app --host 0.0.0.0 --port "$PUERTO" "$@"
