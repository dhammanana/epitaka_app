#!/usr/bin/env bash
# Build downloadable dictionary packages, upload changed zips to the
# `dictionaries` GitHub release tag, and update
# assets/dictionaries_manifest.json.
#
# Usage:
#   scripts/dicts_uploader.sh              # build, upload changed zips, update manifest
#   scripts/dicts_uploader.sh --build-only # build + update manifest, skip upload
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
APP_DIR="$(cd "$SCRIPT_DIR/.." && pwd)"
cd "$APP_DIR"

if ! command -v python3 >/dev/null 2>&1; then
  echo "Error: python3 is required." >&2
  exit 1
fi

SOURCES="scripts/dictionary_tools/sources.json"
TAG="$(python3 -c "import json;print(json.load(open('$SOURCES'))['release_tag'])")"
TITLE="$(python3 -c "import json;print(json.load(open('$SOURCES')).get('release_title','ePitaka Dictionaries'))")"
BUILD_DIR="$(python3 - <<PY
import json
from pathlib import Path
cfg=json.load(open('$SOURCES'))
print((Path('$APP_DIR')/cfg.get('build_dir','../data/dictionary_packages')).resolve())
PY
)"

echo "Building dictionary packages…"
python3 scripts/dictionary_tools/build_dictionaries.py

if [ "${1:-}" = "--build-only" ]; then
  echo "Build only: skipped upload."
  exit 0
fi

if ! command -v gh >/dev/null 2>&1; then
  echo "Error: 'gh' CLI is required to upload dictionaries." >&2
  exit 1
fi

if ! gh release view "$TAG" >/dev/null 2>&1; then
  echo "Creating GitHub release tag '$TAG'…"
  gh release create "$TAG" --title "$TITLE" \
    --notes "Downloadable dictionary databases for ePitaka. Managed by scripts/dicts_uploader.sh. Format and update guide: scripts/dictionary_tools/README.md."
fi

CHANGED_FILE="$BUILD_DIR/changed.txt"
REMOTE_ASSETS="$(gh release view "$TAG" --json assets -q '.assets[].name' 2>/dev/null || true)"
uploaded=0
shopt -s nullglob
for zip_path in "$BUILD_DIR"/*.zip; do
  zip_name="$(basename "$zip_path")"
  changed=0
  if [ -f "$CHANGED_FILE" ] && grep -qxF "$zip_name" "$CHANGED_FILE"; then
    changed=1
  fi
  if [ "$changed" -eq 0 ] && printf '%s\n' "$REMOTE_ASSETS" | grep -qxF "$zip_name"; then
    continue
  fi
  echo "Uploading ${zip_name}..."
  gh release upload "$TAG" "$zip_path" --clobber
  uploaded=$((uploaded + 1))
done

echo "Done. Uploaded $uploaded changed dictionary package(s) to '$TAG'."
echo "Manifest updated: assets/dictionaries_manifest.json"
