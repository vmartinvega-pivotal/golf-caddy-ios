#!/usr/bin/env bash
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
DEFAULT_REPO="$(cd "$SCRIPT_DIR/.." && pwd)"

if [ $# -lt 1 ]; then
  echo "Uso: $0 <ruta_al_zip> [ruta_repositorio_destino] [--commit "mensaje"] [--push] [--deploy] [--deploy-demo] [--clean]"
  exit 1
fi

ZIP_PATH="$1"
shift

TARGET_REPO="$DEFAULT_REPO"
if [ $# -gt 0 ] && [[ ! "$1" =~ ^-- ]]; then
  TARGET_REPO="$1"
  shift
fi

DO_COMMIT=0
COMMIT_MSG="chore: sync golf-caddy-pwa from zip"
DO_PUSH=0
DO_DEPLOY=0
DEPLOY_FLAGS=()

while [[ $# -gt 0 ]]; do
  case "$1" in
    --commit)
      DO_COMMIT=1
      COMMIT_MSG="${2:-$COMMIT_MSG}"
      shift 2
      ;;
    --push)
      DO_PUSH=1
      shift
      ;;
    --deploy)
      DO_DEPLOY=1
      shift
      ;;
    --deploy-demo|--clean)
      DO_DEPLOY=1
      DEPLOY_FLAGS+=("$1")
      shift
      ;;
    *)
      echo "Opción desconocida: $1"
      exit 1
      ;;
  esac
done

if [ ! -f "$ZIP_PATH" ]; then
  echo "❌ No se encuentra el archivo ZIP: $ZIP_PATH"
  exit 1
fi

if ! command -v unzip &> /dev/null; then
  echo "❌ 'unzip' no está instalado. Instálalo con: sudo apt install -y unzip"
  exit 1
fi

if ! command -v rsync &> /dev/null; then
  echo "❌ 'rsync' no está instalado. Instálalo con: sudo apt install -y rsync"
  exit 1
fi

mkdir -p "$TARGET_REPO"
TMP_EXTRACT="$(mktemp -d)"
trap 'rm -rf "$TMP_EXTRACT"' EXIT

echo "📦 Descomprimiendo $ZIP_PATH ..."
unzip -q "$ZIP_PATH" -d "$TMP_EXTRACT"

SRC_ROOT="$TMP_EXTRACT"
SUBENTRIES=("$TMP_EXTRACT"/*)
if [ "${#SUBENTRIES[@]}" -eq 1 ] && [ -d "${SUBENTRIES[0]}" ]; then
  SRC_ROOT="${SUBENTRIES[0]}"
fi

echo "🔄 Sincronizando archivos hacia $TARGET_REPO ..."
rsync -av --delete   --exclude '.git/'   --exclude 'data/'   --exclude '*.db'   --exclude '*.sqlite*'   --exclude '__pycache__/'   --exclude '*.pyc'   --exclude '.env'   "$SRC_ROOT/" "$TARGET_REPO/"

chmod +x "$TARGET_REPO/deploy.sh"
if [ -f "$TARGET_REPO/scripts/sync_from_zip.sh" ]; then
  chmod +x "$TARGET_REPO/scripts/sync_from_zip.sh"
fi

cd "$TARGET_REPO"

if [ -d ".git" ]; then
  echo "📋 Estado en Git:"
  git status -s
  git diff --stat || true

  if [ "$DO_COMMIT" -eq 1 ]; then
    git add -A
    git commit -m "$COMMIT_MSG"
    echo "✅ Commit creado: $COMMIT_MSG"
  fi

  if [ "$DO_PUSH" -eq 1 ]; then
    git push
    echo "🚀 Cambios enviados al remoto Git."
  fi
else
  echo "⚠️ $TARGET_REPO aún no es un repositorio Git."
fi

if [ "$DO_DEPLOY" -eq 1 ]; then
  echo "🐳 Desplegando en $TARGET_REPO ${DEPLOY_FLAGS[*]:-} ..."
  ./deploy.sh "${DEPLOY_FLAGS[@]}"
fi
