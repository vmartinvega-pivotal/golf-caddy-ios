#!/usr/bin/env bash
set -euo pipefail

# Ir a la raíz del repositorio aunque se ejecute desde scripts/
REPO_ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
cd "$REPO_ROOT"

REPO_NAME="golf-caddy-ios"

# La etiqueta ZIP se deriva del código ejecutable, no del historial.
VERSION="$(python3 "$REPO_ROOT/scripts/release_version.py")"
if [[ $# -gt 1 || ( $# -eq 1 && "$1" != "$VERSION" ) ]]; then
  echo "ERROR: versión solicitada '${1:-}' no coincide con código '$VERSION'." >&2
  exit 1
fi

OUT_DIR="$(dirname "$REPO_ROOT")"
ZIP_NAME="${REPO_NAME}-${VERSION}.zip"
ZIP_PATH="${OUT_DIR}/${ZIP_NAME}"
TMP_DIR="$(mktemp -d "$OUT_DIR/.golf-pack.XXXXXX")"
trap 'rm -rf "$TMP_DIR"' EXIT

echo "Empaquetando '${REPO_NAME}' ($VERSION) en: $ZIP_PATH"

# Crear ZIP autocontenido excluyendo artefactos locales, git, entornos virtuales y builds
zip -rq "$TMP_DIR/$ZIP_NAME" . \
  -x ".git/*" \
  -x ".env" \
  -x ".DS_Store" \
  -x "*/.DS_Store" \
  -x "__pycache__/*" \
  -x "*/__pycache__/*" \
  -x "*.pyc" \
  -x ".venv/*" \
  -x "venv/*" \
  -x "env/*" \
  -x ".pytest_cache/*" \
  -x "*.sqlite" \
  -x "*.sqlite3" \
  -x "*.db" \
  -x "data/*" \
  -x "build/*" \
  -x "DerivedData/*" \
  -x "*.xcodeproj/*" \
  -x "*.xcworkspace/*" \
  -x "*.ipa" \
  -x "*.zip"

unzip -tq "$TMP_DIR/$ZIP_NAME"
mv -f "$TMP_DIR/$ZIP_NAME" "$ZIP_PATH"

echo "Listo: ${ZIP_PATH} ($(du -h "$ZIP_PATH" | cut -f1))"
