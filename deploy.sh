#!/usr/bin/env bash
set -euo pipefail

APP_NAME="golf-caddy"
CONTAINER_NAME="golf-caddy-app"

# Cargar variables de .env si existe
if [ -f .env ]; then
  set -a
  # shellcheck disable=SC1091
  source .env
  set +a
fi

BIND_IP="${BIND_IP:-127.0.0.1}"
PORT="${APP_PORT:-8095}"
TUNNEL_TOKEN_VAL="${CLOUDFLARE_TUNNEL_TOKEN:-}"

DO_CLEAN=0
DO_DEMO=0
DO_LIST=0
DO_PUBLIC=0
REMOVE_ID=""

while [[ $# -gt 0 ]]; do
  case "$1" in
    --clean)
      DO_CLEAN=1
      shift
      ;;
    --deploy-demo)
      DO_DEMO=1
      shift
      ;;
    --public)
      DO_PUBLIC=1
      shift
      ;;
    --list)
      DO_LIST=1
      shift
      ;;
    --remove)
      REMOVE_ID="${2:-}"
      if [ -z "$REMOVE_ID" ]; then
        echo "❌ Debes indicar el ID de la ronda a borrar. Ej: ./deploy.sh --remove 2"
        exit 1
      fi
      shift 2
      ;;
    *)
      echo "Opción desconocida: $1"
      echo "Opciones válidas: [--clean] [--deploy-demo] [--public] [--remove <round_id>] [--list]"
      exit 1
      ;;
  esac
done

echo "=========================================="
echo "  Despliegue y Gestión: $APP_NAME"
echo "=========================================="

if ! command -v docker &> /dev/null; then
  echo "❌ Error: Docker no está instalado."
  exit 1
fi

if docker compose version &> /dev/null; then
  COMPOSE_CMD="docker compose"
elif command -v docker-compose &> /dev/null; then
  COMPOSE_CMD="docker-compose"
else
  echo "❌ Error: Docker Compose no está disponible."
  exit 1
fi

# Crear .env desde .env.example si aún no existe
if [ ! -f .env ] && [ -f .env.example ]; then
  cp .env.example .env
  echo "📝 Se ha creado .env a partir de .env.example (edítalo para añadir CLOUDFLARE_TUNNEL_TOKEN)."
fi

mkdir -p ./data

PROFILE_ARGS=()
if [ "$DO_PUBLIC" -eq 1 ] || [ -n "$TUNNEL_TOKEN_VAL" ]; then
  PROFILE_ARGS+=(--profile public)
  echo "🌐 Túnel Cloudflare activo (perfil public habilitado)."
else
  echo "ℹ️  Sin CLOUDFLARE_TUNNEL_TOKEN en .env: arrancando solo en modo local (${BIND_IP}:${PORT})."
fi

if [ "$DO_CLEAN" -eq 1 ]; then
  echo "🧹 Limpiando base de datos local (./data/golf.db*)..."
  $COMPOSE_CMD --profile public down --remove-orphans || true
  rm -f ./data/golf.db ./data/golf.db-wal ./data/golf.db-shm
fi

# Eliminar contenedores previos con el mismo nombre fijo si vienen de otro proyecto Compose
for cname in golf-caddy-app golf-caddy-tunnel; do
  if docker ps -a --format '{{.Names}}' | grep -qx "$cname"; then
    OWNER_PROJECT=$(docker inspect -f '{{index .Config.Labels "com.docker.compose.project"}}' "$cname" 2>/dev/null || true)
    if [ "$OWNER_PROJECT" != "$APP_NAME" ]; then
      echo "♻️  Eliminando contenedor heredado $cname (proyecto: ${OWNER_PROJECT:-ninguno})..."
      docker rm -f "$cname" >/dev/null
    fi
  fi
done

echo "🐳 Construyendo y arrancando contenedores..."
$COMPOSE_CMD "${PROFILE_ARGS[@]}" up -d --build --remove-orphans

docker image prune -f > /dev/null 2>&1 || true

CHECK_HOST="$BIND_IP"
if [ "$CHECK_HOST" = "0.0.0.0" ]; then
  CHECK_HOST="127.0.0.1"
fi

echo "⏳ Esperando a que la API inicialice la base de datos en http://${CHECK_HOST}:${PORT}..."
READY=0
for i in {1..15}; do
  if curl -fsS --noproxy '*' "http://${CHECK_HOST}:${PORT}/api/health" > /dev/null 2>&1; then
    READY=1
    break
  fi
  sleep 1
done

if [ "$READY" -ne 1 ]; then
  echo "❌ El contenedor no respondió en http://${CHECK_HOST}:${PORT}. Revisa logs con: $COMPOSE_CMD logs"
  exit 1
fi

if [ "$DO_DEMO" -eq 1 ]; then
  echo "🎲 Cargando datos de demostración (3 rondas aleatorias)..."
  docker exec "$CONTAINER_NAME" python /app/seed_demo.py
fi

if [ -n "$REMOVE_ID" ]; then
  echo "🗑️ Eliminando ronda ID=${REMOVE_ID}..."
  curl -fsS --noproxy '*' -X DELETE "http://${CHECK_HOST}:${PORT}/api/rounds/${REMOVE_ID}" > /dev/null
  echo "✅ Ronda ${REMOVE_ID} eliminada."
fi

if [ "$DO_LIST" -eq 1 ]; then
  echo "📋 Rondas actuales en base de datos:"
  curl -fsS --noproxy '*' "http://${CHECK_HOST}:${PORT}/api/rounds" | python3 -m json.tool
fi

echo "✅ ¡Operación completada con éxito!"
echo "🏠 Acceso local: http://${CHECK_HOST}:${PORT}"
