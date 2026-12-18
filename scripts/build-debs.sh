#!/usr/bin/env bash
# Build DFSG-separated Debian data & model packages for auritype-data.
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
DATA_STAGE="${1:-${ROOT}/downloaded}"
OUT_DIR="${2:-${ROOT}/dist/packages}"

bash "${ROOT}/scripts/check-version.sh"
mkdir -p "${OUT_DIR}"

STAGE="$(mktemp -d "${TMPDIR:-/tmp}/auritype-data-deb-XXXXXX")"
trap 'rm -rf "${STAGE}"' EXIT

SRC="${STAGE}/auritype-data"
mkdir -p "${SRC}"
cp -a "${ROOT}/models" "${ROOT}/lexicons" "${SRC}/"
cp -a "${ROOT}/packaging/debian" "${SRC}/debian"
chmod +x "${SRC}/debian/rules"

(cd "${SRC}" && AURI_DATA_STAGE="${DATA_STAGE}" dpkg-buildpackage -A -us -uc)
mv -f "${STAGE}"/*.deb "${OUT_DIR}/"
ls -lh "${OUT_DIR}"/*.deb
