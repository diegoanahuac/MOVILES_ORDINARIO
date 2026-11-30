#!/usr/bin/env bash
# Arranca el servicio web en 0.0.0.0:8000 para que lo alcancen el simulador y el iPhone por Wi-Fi.
set -euo pipefail

cd "$(dirname "$0")"
VENV="${HUELLAS_VENV:-$HOME/.venvs/huellas-backend}"
PUERTO="${PUERTO:-8000}"
IP_MAC="$(ipconfig getifaddr en0 2>/dev/null || ipconfig getifaddr en1 2>/dev/null || echo '<IP-de-la-Mac>')"

echo "Huellas API"
echo "  Simulador:       http://127.0.0.1:${PUERTO}"
echo "  iPhone (Wi-Fi):  http://${IP_MAC}:${PUERTO}"
echo "  Documentación:   http://127.0.0.1:${PUERTO}/docs"
echo

exec "$VENV/bin/python" -m uvicorn app.main:app --host 0.0.0.0 --port "$PUERTO" "$@"
