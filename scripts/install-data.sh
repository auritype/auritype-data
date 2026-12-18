#!/usr/bin/env bash
# Install fetched AURILEX segments and the optional 4M model into the shared
# runtime paths. Debian and RPM packages install this same tree.
#
# Usage:
#   sudo make install
#   DESTDIR=/tmp/stage bash scripts/install-data.sh [downloaded-dir]
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
STAGE="${1:-${ROOT}/downloaded}"
PREFIX="${PREFIX:-/usr}"
DESTDIR="${DESTDIR:-}"
SHARE="${DESTDIR}${PREFIX}/share/auritype"

if [[ -z "${DESTDIR}" && "$(id -u)" -ne 0 ]]; then
  echo "ERROR: run 'make fetch' as yourself, then 'sudo make install'" >&2
  exit 1
fi

install_space() {
  local space="$1"
  local src="${STAGE}/lexicons/${space}"
  local man="${src}/manifest.json"
  local seg sha dst
  [[ -f "${man}" ]] || {
    echo "ERROR: missing ${man}" >&2
    echo "       run 'make fetch' first (AURI_DATA_MIRROR=file:///... for an offline copy)" >&2
    exit 1
  }
  seg="$(sed -n 's/.*"path": *"\([^"]*\)".*/\1/p' "${man}" | head -n1)"
  sha="$(sed -n 's/.*"sha256": *"\([0-9a-f]*\)".*/\1/p' "${man}" | head -n1)"
  [[ -n "${seg}" && -n "${sha}" && -f "${src}/${seg}" ]] || {
    echo "ERROR: ${space} manifest has no usable segment" >&2
    exit 1
  }
  echo "${sha}  ${src}/${seg}" | sha256sum -c --quiet -
  dst="${SHARE}/lexicons/${space}"
  install -d "${dst}/segments"
  install -m 644 "${man}" "${dst}/manifest.json"
  install -m 644 "${src}/${seg}" "${dst}/${seg}"
  echo "Installed ${space} -> ${dst}/${seg}"
}

for space in pinyin wubi86 wubi98; do
  install_space "${space}"
done

model="${STAGE}/models/auri-rerank-4m.safetensors"
if [[ -f "${model}" ]]; then
  install -D -m 644 "${model}" "${SHARE}/models/auri-rerank-4m.safetensors"
  install -D -m 644 "${ROOT}/models/auri-rerank-4m/LICENSE" \
    "${SHARE}/models/auri-rerank-4m.LICENSE"
  install -D -m 644 "${ROOT}/models/auri-rerank-4m/NOTICE" \
    "${SHARE}/models/auri-rerank-4m.NOTICE"
  echo "Installed model-4m -> ${SHARE}/models/auri-rerank-4m.safetensors"
else
  echo "SKIP: model-4m not in ${STAGE} (the engine still runs without it)"
fi
