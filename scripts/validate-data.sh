#!/usr/bin/env bash
# Validate data-manifest.json and the in-repo lexicon/model metadata.
# No network and no downloaded binaries required; suitable for CI.
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"

python3 - "${ROOT}" <<'PY'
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

if errors:
    for line in errors:
        print(f"ERROR: {line}", file=sys.stderr)
    sys.exit(1)
print("OK  data-manifest.json + lexicon/model metadata valid")
PY
