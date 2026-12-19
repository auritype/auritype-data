#!/usr/bin/env bash
# 校验已构建的 data 包内容与仓库 manifest 一致（发布前强门禁）。
#
# 用法: bash scripts/verify-packages.sh [dist_root]
#   从 dist/packages/*.deb 与 dist/rpms/*.rpm 解包，逐一核对：
#   - lexicons/<space>/segments/base-1.alx 的 SHA-256 == lexicons/<space>/manifest.json
#   - models/auri-rerank-4m.safetensors 的 SHA-256 == data-manifest.json
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
DIST="${1:-${ROOT}/dist}"

die() { echo "FAIL: $*" >&2; exit 1; }
ok()  { echo "  OK: $*"; }

manifest_sha() {
  python3 -c "import json,sys; m=json.load(open(sys.argv[1])); print(m['segments'][0]['sha256'])" "$1"
}
model_sha() {
  python3 -c "import json; d=json.load(open('data-manifest.json')); print(d['models']['auri-rerank-4m']['sha256'])"
}
sha_of() { sha256sum "$1" | cut -d' ' -f1; }

check_tree() {
  # $1 = extracted root containing usr/share/auritype/...
  local root="$1" label="$2"
  local space want got
  for space in pinyin wubi86 wubi98; do
    local alx="${root}/usr/share/auritype/lexicons/${space}/segments/base-1.alx"
    if [ -f "${alx}" ]; then
      want="$(manifest_sha "${ROOT}/lexicons/${space}/manifest.json")"
      got="$(sha_of "${alx}")"
      [ "${got}" = "${want}" ] || die "${label}: ${space} base-1.alx sha256 ${got} != manifest ${want}"
      ok "${label}: ${space} base-1.alx matches manifest"
    fi
  done
  local model="${root}/usr/share/auritype/models/auri-rerank-4m.safetensors"
  if [ -f "${model}" ]; then
    want="$(model_sha)"
    got="$(sha_of "${model}")"
    [ "${got}" = "${want}" ] || die "${label}: model sha256 ${got} != data-manifest ${want}"
    ok "${label}: model matches data-manifest"
  fi
}

shopt -s nullglob
debs=("${DIST}"/packages/*.deb)
rpms=("${DIST}"/rpms/*.rpm)
shopt -u nullglob
[ ${#debs[@]} -gt 0 ] || die "no .deb under ${DIST}/packages"
[ ${#rpms[@]} -gt 0 ] || die "no .rpm under ${DIST}/rpms"

work="$(mktemp -d)"
trap 'rm -rf "${work}"' EXIT

for deb in "${debs[@]}"; do
  deb="$(cd "$(dirname "${deb}")" && pwd)/$(basename "${deb}")"
  d="${work}/deb-$(basename "${deb}" .deb)"
  mkdir -p "${d}"
  dpkg-deb -x "${deb}" "${d}"
  check_tree "${d}" "$(basename "${deb}")"
done

for rpm in "${rpms[@]}"; do
  rpm="$(cd "$(dirname "${rpm}")" && pwd)/$(basename "${rpm}")"
  d="${work}/rpm-$(basename "${rpm}" .rpm)"
  mkdir -p "${d}"
  (cd "${d}" && rpm2cpio "${rpm}" | cpio -idm --quiet)
  check_tree "${d}" "$(basename "${rpm}")"
done

echo "== verify-packages: ALL PASSED =="
