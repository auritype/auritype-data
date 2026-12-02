#!/usr/bin/env bash
# Cross-platform fetcher for auritype-data assets (reads data-manifest.json).
# Supports custom mirrors and offline local directories via AURI_DATA_MIRROR.
#
# Usage:
#   bash scripts/fetch-data.sh [--out <dir>] [--format zst|raw] [--only pinyin,wubi86,wubi98,model-4m]
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
MANIFEST="${ROOT}/data-manifest.json"
OUT="${ROOT}/downloaded"
FORMAT="zst"
ONLY="pinyin,wubi86,wubi98,model-4m"
MIRROR="${AURI_DATA_MIRROR:-}"

while [ $# -gt 0 ]; do
  case "$1" in
    --out) OUT="${2:?--out requires a dir}"; shift 2 ;;
    --format) FORMAT="${2:?--format requires zst|raw}"; shift 2 ;;
    --only) ONLY="${2:?--only requires comma list}"; shift 2 ;;
    -h|--help) sed -n '2,7p' "${BASH_SOURCE[0]}" | sed 's/^# \{0,1\}//'; exit 0 ;;
    *) echo "ERROR: unknown arg: $1" >&2; exit 2 ;;
  esac
done

python3 - "${MANIFEST}" "${OUT}" "${FORMAT}" "${ONLY}" "${MIRROR}" <<'PY'
import hashlib, json, os, pathlib, shutil, subprocess, sys, urllib.request

manifest_path, out_root, fmt, only_csv, mirror = sys.argv[1:6]
data = json.loads(pathlib.Path(manifest_path).read_text(encoding="utf-8"))
base_mirror = (mirror or data["default_mirror"]).rstrip("/")
selected = {x.strip() for x in only_csv.split(",") if x.strip()}
out = pathlib.Path(out_root)
out.mkdir(parents=True, exist_ok=True)


def sha256_file(path: pathlib.Path) -> str:
    h = hashlib.sha256()
    with path.open("rb") as f:
        for chunk in iter(lambda: f.read(1 << 20), b""):
            h.update(chunk)
    return h.hexdigest()


def fetch(rel_path: str, dst: pathlib.Path) -> None:
    if base_mirror.startswith("file://"):
        src = pathlib.Path(base_mirror[7:]) / rel_path
        shutil.copy2(src, dst)
    elif os.path.isdir(base_mirror):
        src = pathlib.Path(base_mirror) / rel_path
        shutil.copy2(src, dst)
    else:
        url = f"{base_mirror}/{rel_path}"
        with urllib.request.urlopen(url) as resp, dst.open("wb") as f:
            shutil.copyfileobj(resp, f)


for name, item in data["profiles"]["full"]["lexicons"].items():
    if name not in selected:
        continue
    dst = out / "lexicons" / name / "segments" / "base-1.alx"
    dst.parent.mkdir(parents=True, exist_ok=True)
    man_dst = out / "lexicons" / name / "manifest.json"
    fetch(item["manifest_path"], man_dst)
    if dst.is_file() and sha256_file(dst) == item["raw_sha256"]:
        print(f"  OK  {name}: cached ({item['raw_sha256'][:12]})")
        continue
    use_zst = fmt == "zst" and shutil.which("zstd") is not None and "zst_path" in item
    tmp = dst.with_suffix(".alx.part")
    if use_zst:
        zst_tmp = dst.with_suffix(".alx.zst.part")
        print(f"  GET {name}: {item['zst_path']}")
        fetch(item["zst_path"], zst_tmp)
        got_zst = sha256_file(zst_tmp)
        if got_zst != item["zst_sha256"]:
            zst_tmp.unlink(missing_ok=True)
            sys.exit(f"ERROR: zst SHA-256 mismatch for {name}: {got_zst}")
        subprocess.run(["zstd", "-d", "-f", "-q", str(zst_tmp), "-o", str(tmp)], check=True)
        zst_tmp.unlink(missing_ok=True)
    else:
        print(f"  GET {name}: {item['raw_path']}")
        fetch(item["raw_path"], tmp)
    got = sha256_file(tmp)
    if got != item["raw_sha256"]:
        tmp.unlink(missing_ok=True)
        sys.exit(f"ERROR: raw SHA-256 mismatch for {name}: {got}")
    tmp.replace(dst)
    print(f"  OK  {name}: verified ({got[:12]})")

if "model-4m" in selected:
    m = data["models"]["auri-rerank-4m"]
    dst = out / "models" / "auri-rerank-4m.safetensors"
    dst.parent.mkdir(parents=True, exist_ok=True)
    if dst.is_file() and sha256_file(dst) == m["sha256"]:
        print(f"  OK  model-4m: cached ({m['sha256'][:12]})")
    else:
        tmp = dst.with_suffix(".part")
        print(f"  GET model-4m: {m['path']}")
        fetch(m["path"], tmp)
        got = sha256_file(tmp)
        if got != m["sha256"]:
            tmp.unlink(missing_ok=True)
            sys.exit(f"ERROR: model-4m SHA-256 mismatch: {got}")
        tmp.replace(dst)
        print(f"  OK  model-4m: verified ({got[:12]})")
PY
