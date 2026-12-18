#!/usr/bin/env bash
# Cross-platform fetcher for auritype-data assets (reads data-manifest.json).
# Supports custom mirrors and offline local directories via AURI_DATA_MIRROR,
# or the unified mirror root AURI_MIRROR. Mirror layout, tried in order:
#   1. flat:          <mirror>/<filename>           (one directory holds all
#                                                    repos' files by basename;
#                                                    see scripts/export-mirror.sh)
#   2. release-style: <mirror>/<tag>/<filename>     (AURI_DATA_MIRROR as the
#                                                    releases/download root)
#   3. org mirror:    <mirror>/auritype-data/releases/download/<tag>/<filename>
#                                                    (AURI_MIRROR only)
# Lexicon *-manifest.json files are taken from this repo when present, so a
# mirror never needs to carry them. Downloaded blobs are also
# kept in a shared content-addressed cache (${AURI_CACHE_DIR:-~/.cache/auritype}/sha256/<sha256>,
# set AURI_CACHE_DIR=off to disable) so the same lexicon/model bytes are only
# fetched once across repos (libauri fetch-lexicons uses the same cache).
#
# Usage:
#   bash scripts/fetch-data.sh [--out <dir>] [--format zst|raw] [--only pinyin,wubi86,wubi98,model-4m]
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
MANIFEST="${ROOT}/data-manifest.json"
OUT="${ROOT}"
FORMAT="zst"
ONLY="pinyin,wubi86,wubi98,model-4m"
MIRROR_MODE="default"
MIRROR="${AURI_DATA_MIRROR:-}"
if [ -n "${MIRROR}" ]; then
  MIRROR_MODE="specific"
elif [ -n "${AURI_MIRROR:-}" ]; then
  MIRROR="${AURI_MIRROR}"
  MIRROR_MODE="unified"
fi

while [ $# -gt 0 ]; do
  case "$1" in
    --out) OUT="${2:?--out requires a dir}"; shift 2 ;;
    --format) FORMAT="${2:?--format requires zst|raw}"; shift 2 ;;
    --only) ONLY="${2:?--only requires comma list}"; shift 2 ;;
    -h|--help) sed -n '2,16p' "${BASH_SOURCE[0]}" | sed 's/^# \{0,1\}//'; exit 0 ;;
    *) echo "ERROR: unknown arg: $1" >&2; exit 2 ;;
  esac
done

python3 - "${MANIFEST}" "${OUT}" "${FORMAT}" "${ONLY}" "${MIRROR}" "${MIRROR_MODE}" "${ROOT}" <<'PY'
import hashlib, json, os, pathlib, shutil, subprocess, sys, urllib.error, urllib.request

manifest_path, out_root, fmt, only_csv, mirror, mirror_mode, repo_root = sys.argv[1:8]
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


def _cache_root() -> pathlib.Path | None:
    raw = os.environ.get("AURI_CACHE_DIR", "")
    if raw in ("off", "none"):
        return None
    if raw:
        return pathlib.Path(raw)
    base = os.environ.get("XDG_CACHE_HOME") or str(pathlib.Path.home() / ".cache")
    return pathlib.Path(base) / "auritype"


CACHE_ROOT = _cache_root()


def cache_lookup(sha: str) -> pathlib.Path | None:
    if CACHE_ROOT is None:
        return None
    blob = CACHE_ROOT / "sha256" / sha
    if blob.is_file() and sha256_file(blob) == sha:
        return blob
    return None


def cache_store(src: pathlib.Path, sha: str) -> None:
    if CACHE_ROOT is None:
        return
    dest_dir = CACHE_ROOT / "sha256"
    dest_dir.mkdir(parents=True, exist_ok=True)
    dest = dest_dir / sha
    if dest.is_file() and sha256_file(dest) == sha:
        return
    tmp = dest.with_suffix(".part")
    shutil.copy2(src, tmp)
    tmp.replace(dest)


def candidates(rel_path: str) -> list[str]:
    """Mirror-relative locations for one asset, in the order tried."""
    name = pathlib.PurePosixPath(rel_path).name
    out_c: list[str] = []
    def add(c: str) -> None:
        if c not in out_c:
            out_c.append(c)
    if mirror_mode in ("specific", "unified"):
        add(name)  # flat: every asset by basename in one directory
    add(rel_path)  # <mirror>/<tag>/<filename> (releases/download root)
    if mirror_mode == "unified":
        add(f"auritype-data/releases/download/{rel_path}")
    return out_c


def fetch(rel_path: str, dst: pathlib.Path) -> None:
    """Copy/download the first candidate that exists; raise if none does."""
    cands = candidates(rel_path)
    if base_mirror.startswith("file://"):
        root = pathlib.Path(base_mirror[7:])
        for rel in cands:
            src = root / rel
            if src.is_file():
                shutil.copy2(src, dst)
                return
        raise FileNotFoundError(
            f"{rel_path} not found under {root} (tried: {', '.join(cands)})")
    if os.path.isdir(base_mirror):
        root = pathlib.Path(base_mirror)
        for rel in cands:
            src = root / rel
            if src.is_file():
                shutil.copy2(src, dst)
                return
        raise FileNotFoundError(
            f"{rel_path} not found under {root} (tried: {', '.join(cands)})")
    last_err: Exception | None = None
    for rel in cands:
        url = f"{base_mirror}/{rel}"
        try:
            with urllib.request.urlopen(url) as resp, dst.open("wb") as f:
                shutil.copyfileobj(resp, f)
            return
        except (urllib.error.HTTPError, urllib.error.URLError) as exc:
            last_err = exc
            dst.unlink(missing_ok=True)
            continue
    raise FileNotFoundError(f"{rel_path} not fetchable from {base_mirror} "
                            f"(tried: {', '.join(cands)}): {last_err}")


for name, item in data["profiles"]["full"]["lexicons"].items():
    if name not in selected:
        continue
    dst = out / "lexicons" / name / "segments" / "base-1.alx"
    dst.parent.mkdir(parents=True, exist_ok=True)
    man_dst = out / "lexicons" / name / "manifest.json"
    # The release manifest is tracked in this repo; prefer it so mirrors
    # never need to carry *-manifest.json files. Skip copy when --out is the
    # repo root itself (already in place).
    inrepo_man = pathlib.Path(repo_root) / "lexicons" / name / "manifest.json"
    if inrepo_man.is_file():
        if inrepo_man.resolve() != man_dst.resolve():
            shutil.copy2(inrepo_man, man_dst)
    else:
        fetch(item["manifest_path"], man_dst)
    if dst.is_file() and sha256_file(dst) == item["raw_sha256"]:
        print(f"  OK  {name}: cached ({item['raw_sha256'][:12]})")
        cache_store(dst, item["raw_sha256"])
        continue
    blob = cache_lookup(item["raw_sha256"])
    if blob is not None:
        shutil.copy2(blob, dst)
        print(f"  OK  {name}: cache hit ({item['raw_sha256'][:12]})")
        continue
    use_zst = fmt == "zst" and shutil.which("zstd") is not None and "zst_path" in item
    tmp = dst.with_suffix(".alx.part")
    fetched = False
    if use_zst:
        zst_tmp = dst.with_suffix(".alx.zst.part")
        print(f"  GET {name}: {item['zst_path']}")
        try:
            fetch(item["zst_path"], zst_tmp)
        except FileNotFoundError as exc:
            # Raw-only mirrors (e.g. an exported flat directory) have no
            # .alx.zst; fall through to the raw asset below.
            print(f"  WARN {name}: no .zst asset ({exc}); trying raw")
            zst_tmp.unlink(missing_ok=True)
        else:
            got_zst = sha256_file(zst_tmp)
            if got_zst != item["zst_sha256"]:
                print(f"  WARN {name}: zst SHA-256 mismatch ({got_zst[:12]}), trying raw")
                zst_tmp.unlink(missing_ok=True)
            else:
                subprocess.run(["zstd", "-d", "-f", "-q", str(zst_tmp), "-o", str(tmp)], check=True)
                zst_tmp.unlink(missing_ok=True)
                fetched = True
    if not fetched:
        print(f"  GET {name}: {item['raw_path']}")
        fetch(item["raw_path"], tmp)
    got = sha256_file(tmp)
    if got != item["raw_sha256"]:
        tmp.unlink(missing_ok=True)
        sys.exit(f"ERROR: raw SHA-256 mismatch for {name}: {got}")
    tmp.replace(dst)
    cache_store(dst, got)
    print(f"  OK  {name}: verified ({got[:12]})")

if "model-4m" in selected:
    m = data["models"]["auri-rerank-4m"]
    dst = out / "models" / "auri-rerank-4m.safetensors"
    dst.parent.mkdir(parents=True, exist_ok=True)
    if dst.is_file() and sha256_file(dst) == m["sha256"]:
        print(f"  OK  model-4m: cached ({m['sha256'][:12]})")
        cache_store(dst, m["sha256"])
    elif (blob := cache_lookup(m["sha256"])) is not None:
        shutil.copy2(blob, dst)
        print(f"  OK  model-4m: cache hit ({m['sha256'][:12]})")
    else:
        tmp = dst.with_suffix(".part")
        print(f"  GET model-4m: {m['path']}")
        fetch(m["path"], tmp)
        got = sha256_file(tmp)
        if got != m["sha256"]:
            tmp.unlink(missing_ok=True)
            sys.exit(f"ERROR: model-4m SHA-256 mismatch: {got}")
        tmp.replace(dst)
        cache_store(dst, got)
        print(f"  OK  model-4m: verified ({got[:12]})")
PY
