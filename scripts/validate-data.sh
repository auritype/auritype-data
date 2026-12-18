#!/usr/bin/env bash
# Validate data-manifest.json and the in-repo lexicon/model metadata.
# No network required; suitable for CI. When staged binaries are present
# (maintainer stage or post-fetch tree), their SHA-256/size are also verified
# against data-manifest.json and the tracked per-space manifests.
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"

python3 - "${ROOT}" <<'PY'
import hashlib
import json
import pathlib
import sys

root = pathlib.Path(sys.argv[1])
errors = []

def err(msg):
    errors.append(msg)

manifest_path = root / "data-manifest.json"
try:
    data = json.loads(manifest_path.read_text(encoding="utf-8"))
except Exception as exc:  # noqa: BLE001
    print(f"ERROR: cannot parse {manifest_path}: {exc}", file=sys.stderr)
    sys.exit(1)

if data.get("schema") != "auritype.data.manifest/1":
    err(f"unexpected schema: {data.get('schema')!r}")

lexicons = data.get("profiles", {}).get("full", {}).get("lexicons", {})
lexicons_tag = data.get("lexicons_tag", "")
if not lexicons_tag:
    err("manifest missing lexicons_tag (single source for sibling repos' fetchers)")
model_tag = data.get("model_4m_tag", "")
if not model_tag:
    err("manifest missing model_4m_tag (single source for sibling repos' fetchers)")
for space in ("pinyin", "wubi86", "wubi98"):
    item = lexicons.get(space)
    if not item:
        err(f"manifest missing lexicon profile: {space}")
        continue
    for key in ("license", "manifest_path", "raw_path", "raw_sha256", "raw_size"):
        if key not in item:
            err(f"{space}: missing {key}")
    # Published paths must live under the lexicons_tag release directory;
    # sibling fetchers derive the tag from this manifest, so a stray path
    # prefix would silently fetch from the wrong release.
    for key in ("manifest_path", "raw_path", "zst_path"):
        if key in item and lexicons_tag and not str(item[key]).startswith(lexicons_tag + "/"):
            err(f"{space}: {key}={item[key]!r} not under lexicons_tag {lexicons_tag!r}")
    # In-repo metadata must exist and agree with the published manifest name.
    local_manifest = root / "lexicons" / space / "manifest.json"
    if not local_manifest.is_file():
        err(f"{space}: missing {local_manifest.relative_to(root)}")
    if space != "pinyin":
        for name in ("LICENSE", "README.md"):
            if not (root / "lexicons" / space / name).is_file():
                err(f"{space}: missing lexicons/{space}/{name}")

model = data.get("models", {}).get("auri-rerank-4m", {})
if not model:
    err("manifest missing models.auri-rerank-4m")
else:
    for key in ("version", "license", "path", "sha256", "size"):
        if key not in model:
            err(f"auri-rerank-4m: missing {key}")
    if model.get("dfsg_free") is not False:
        err("auri-rerank-4m: dfsg_free must be false (LicenseRef-AuriRerank-Model)")
    if model_tag and not str(model.get("path", "")).startswith(model_tag + "/"):
        err(f"auri-rerank-4m: path={model.get('path')!r} not under model_4m_tag {model_tag!r}")
    for name in ("LICENSE", "NOTICE", "SHA256SUMS"):
        if not (root / "models" / "auri-rerank-4m" / name).is_file():
            err(f"auri-rerank-4m: missing models/auri-rerank-4m/{name}")

def sha256_of(p):
    h = hashlib.sha256()
    with p.open("rb") as fh:
        for chunk in iter(lambda: fh.read(1 << 20), b""):
            h.update(chunk)
    return h.hexdigest()

def check_file(label, p, want_sha, want_size):
    if want_sha and sha256_of(p) != want_sha:
        err(f"{label}: sha256 mismatch for {p.relative_to(root)}")
    if want_size is not None and p.stat().st_size != want_size:
        err(f"{label}: size mismatch for {p.relative_to(root)}")

for space in ("pinyin", "wubi86", "wubi98"):
    item = lexicons.get(space, {})
    seg = root / "lexicons" / space / "segments" / "base-1.alx"
    if seg.is_file():
        check_file(space, seg, item.get("raw_sha256"), item.get("raw_size"))
        try:
            local = json.loads((root / "lexicons" / space / "manifest.json").read_text(encoding="utf-8"))
            seg0 = local["segments"][0]
            if seg0.get("sha256") != item.get("raw_sha256") or seg0.get("size") != item.get("raw_size"):
                err(f"{space}: lexicons/{space}/manifest.json disagrees with data-manifest.json raw hash/size")
        except Exception as exc:  # noqa: BLE001
            err(f"{space}: cannot parse tracked manifest.json: {exc}")
    zst = seg.with_name("base-1.alx.zst")
    if zst.is_file() and item.get("zst_sha256"):
        check_file(f"{space}.zst", zst, item.get("zst_sha256"), item.get("zst_size"))

model_file = root / "models" / "auri-rerank-4m.safetensors"
if model_file.is_file() and model.get("sha256"):
    check_file("auri-rerank-4m", model_file, model.get("sha256"), model.get("size"))

if errors:
    for line in errors:
        print(f"ERROR: {line}", file=sys.stderr)
    sys.exit(1)
print("OK  data-manifest.json + lexicon/model metadata valid")
PY
