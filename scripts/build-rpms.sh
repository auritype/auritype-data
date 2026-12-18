#!/usr/bin/env bash
# Build the noarch lexicon and model RPMs from an already-fetched data stage.
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
STAGE="${1:-${ROOT}}"
OUT_DIR="${2:-${ROOT}/dist/rpms}"

command -v rpmbuild >/dev/null 2>&1 || {
  echo "ERROR: rpmbuild is required (dnf install rpm-build)" >&2
  exit 1
}
[ -f "${STAGE}/lexicons/pinyin/segments/base-1.alx" ] || {
  echo "ERROR: missing ${STAGE}/lexicons/pinyin/segments/base-1.alx. Run 'make fetch' first." >&2
  exit 1
}

bash "${ROOT}/scripts/check-version.sh"

FULL_VER="$(tr -d '[:space:]' < "${ROOT}/VERSION")"
PKG_VERSION="${FULL_VER%-*}"
PKG_RELEASE="${FULL_VER##*-}"

mkdir -p "${OUT_DIR}"
TOPDIR="$(mktemp -d "${TMPDIR:-/tmp}/auritype-data-rpm-XXXXXX")"
trap 'rm -rf "${TOPDIR}"' EXIT
mkdir -p "${TOPDIR}"/{BUILD,BUILDROOT,RPMS,SOURCES,SPECS,SRPMS}

export AURI_SRC_ROOT="${ROOT}"
export AURI_DATA_STAGE="${STAGE}"
rpmbuild -bb \
  --define "_topdir ${TOPDIR}" \
  --define "pkg_version ${PKG_VERSION}" \
  --define "pkg_release ${PKG_RELEASE}" \
  "${ROOT}/packaging/rpm/auritype-data.spec"
find "${TOPDIR}/RPMS" -type f -name '*.rpm' -exec cp -f {} "${OUT_DIR}/" \;
ls -lh "${OUT_DIR}"/*.rpm
