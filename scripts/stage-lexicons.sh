#!/usr/bin/env bash
# Stage freshly built lexicons into this repo for publishing.
#
# Input: a libauri lexicon build root (the OUT= of `make lexicon-build-*` in
# libauri, after `gate-lexicon` passes):
#   <root>/<space>/{manifest.json, segments/base-1.alx}
#   for space in pinyin wubi86 wubi98 (wubi also carries LICENSE/README.md)
#
# Per space this script:
#   - copies manifest.json + segments/base-1.alx into lexicons/<space>/
#     (the tracked manifest; the .alx itself stays gitignored)
#   - (re)creates segments/base-1.alx.zst with pinned parameters
#     (`zstd -19 -T1`: fixed level + single thread, so the compressed bytes
#     are reproducible for a given input and zstd format version)
#   - refreshes raw/zst SHA-256 + sizes in data-manifest.json (tags untouched)
#   - assembles dist/release-assets/<lexicons_tag>/ with the renamed upload
#     set (<space>-manifest.json, <space>-base-1.alx[.zst]) for the GitHub
#     Release named by lexicons_tag
#   - runs scripts/validate-data.sh (now hash-verifying the staged binaries)
#
# Usage: scripts/stage-lexicons.sh [<build-root>]
#        default build root: ../libauri/data/lexicons
# After staging: bump VERSION/changelog/lexicons_tag if this is a new release,
# commit, then upload dist/release-assets/<tag>/ to the GitHub Release.
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
BUILD_ROOT="${1:-${ROOT}/../libauri/data/lexicons}"

command -v zstd >/dev/null 2>&1 || {
  echo "ERROR: zstd is required (sudo apt install zstd)" >&2
  exit 1
}
command -v python3 >/dev/null 2>&1 || {
  echo "ERROR: python3 is required" >&2
  exit 1
}
[ -d "${BUILD_ROOT}" ] || {
  echo "ERROR: build root not found: ${BUILD_ROOT}" >&2
  echo "       build first (libauri): make lexicon-build-pinyin lexicon-build-wubi" >&2
  exit 1
}
BUILD_ROOT="$(cd "${BUILD_ROOT}" && pwd)"

SPACES=(pinyin wubi86 wubi98)
for space in "${SPACES[@]}"; do
  for f in "${BUILD_ROOT}/${space}/manifest.json" "${BUILD_ROOT}/${space}/segments/base-1.alx"; do
    [ -f "${f}" ] || {
      echo "ERROR: missing ${f}" >&2
      exit 1
    }
  done
done

for space in "${SPACES[@]}"; do
  stage_dir="${ROOT}/lexicons/${space}"
  mkdir -p "${stage_dir}/segments"
  cp "${BUILD_ROOT}/${space}/manifest.json" "${stage_dir}/manifest.json"
  cp "${BUILD_ROOT}/${space}/segments/base-1.alx" "${stage_dir}/segments/base-1.alx"
  zstd -19 -T1 -q -f "${stage_dir}/segments/base-1.alx" -o "${stage_dir}/segments/base-1.alx.zst"
  echo "staged ${space}"
done

python3 - "${ROOT}" <<'PY'
import hashlib, json, pathlib, sys

root = pathlib.Path(sys.argv[1])
manifest_path = root / "data-manifest.json"
data = json.loads(manifest_path.read_text(encoding="utf-8"))

def digest(p):
    h = hashlib.sha256()
    with p.open("rb") as fh:
        for chunk in iter(lambda: fh.read(1 << 20), b""):
            h.update(chunk)
    return h.hexdigest(), p.stat().st_size

lexicons = data["profiles"]["full"]["lexicons"]
for space in ("pinyin", "wubi86", "wubi98"):
    seg = root / "lexicons" / space / "segments" / "base-1.alx"
    zst = seg.with_name("base-1.alx.zst")
    raw_sha, raw_size = digest(seg)
    zst_sha, zst_size = digest(zst)
    item = lexicons[space]
    item["raw_sha256"], item["raw_size"] = raw_sha, raw_size
    item["zst_sha256"], item["zst_size"] = zst_sha, zst_size
    print(f"{space}: raw={raw_sha[:12]}… zst={zst_sha[:12]}…")

manifest_path.write_text(json.dumps(data, indent=2, ensure_ascii=False) + "\n")
print(f"lexicons_tag={data['lexicons_tag']}")
PY

TAG="$(python3 -c 'import json,sys; print(json.load(open(sys.argv[1]))["lexicons_tag"])' "${ROOT}/data-manifest.json")"
ASSET_DIR="${ROOT}/dist/release-assets/${TAG}"
mkdir -p "${ASSET_DIR}"
for space in "${SPACES[@]}"; do
  cp -al "${ROOT}/lexicons/${space}/manifest.json" "${ASSET_DIR}/${space}-manifest.json" 2>/dev/null \
    || cp "${ROOT}/lexicons/${space}/manifest.json" "${ASSET_DIR}/${space}-manifest.json"
  cp -al "${ROOT}/lexicons/${space}/segments/base-1.alx" "${ASSET_DIR}/${space}-base-1.alx" 2>/dev/null \
    || cp "${ROOT}/lexicons/${space}/segments/base-1.alx" "${ASSET_DIR}/${space}-base-1.alx"
  cp -al "${ROOT}/lexicons/${space}/segments/base-1.alx.zst" "${ASSET_DIR}/${space}-base-1.alx.zst" 2>/dev/null \
    || cp "${ROOT}/lexicons/${space}/segments/base-1.alx.zst" "${ASSET_DIR}/${space}-base-1.alx.zst"
  # Per-space license/readme ride along with the assets (CC-BY/GPL attribution).
  for extra in LICENSE README.md; do
    if [ -f "${ROOT}/lexicons/${space}/${extra}" ]; then
      cp -al "${ROOT}/lexicons/${space}/${extra}" "${ASSET_DIR}/${space}-${extra}" 2>/dev/null \
        || cp "${ROOT}/lexicons/${space}/${extra}" "${ASSET_DIR}/${space}-${extra}"
    fi
  done
done

bash "${ROOT}/scripts/validate-data.sh"

echo
echo "== staged OK =="
echo "release assets: ${ASSET_DIR}/"
echo "next: bump VERSION/changelog/lexicons_tag if needed, commit, upload assets to the ${TAG} GitHub Release"
