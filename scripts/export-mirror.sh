#!/usr/bin/env bash
# Export every downloadable AuriType asset into ONE flat directory (or a
# single tarball of it) that any repo can consume through AURI_MIRROR.
#
# Why: lexicons < pinyin/wubi86/wubi98 >-base-1.alx, the 4M model, the panel
# fonts and (optionally) the pinned upstream .deb/.rpm packages all have
# globally unique basenames, so they can live side by side in one directory
# or behind one static URL — no <repo>/releases/download/<tag>/ tree to
# recreate by hand. Point any fetcher at it:
#
#   AURI_MIRROR=/path/to/mirror make -C auritype-data fetch
#   AURI_MIRROR=/path/to/mirror make -C libauri fetch
#   AURI_MIRROR=/path/to/mirror make -C ibus-auritype fetch
#   AURI_MIRROR=https://your-host/auritype/ make -C ibus-auritype bundle-deb
#
# Canonical bytes exported are the raw .alx segments (pinned by
# raw_sha256 in data-manifest.json); fetchers accept them directly, and a
# .tar.zst of the directory compresses to roughly the .alx.zst size.
# Missing assets are fetched first (shared SHA-256 cache / mirrors apply);
# use --no-fetch to export only what is already on this machine (hardlinks,
# no duplication) and fail if something is missing. Fonts are collected
# from the sibling ibus-auritype checkout ($IBUS_SRC, default ../ibus-auritype).
#
# Usage:
#   bash scripts/export-mirror.sh [--out <dir>] [--tar-zst[=<file>]] [--tar[=<file>]]
#                                 [--with-packages=none|deb|rpm|all] [--no-model]
#                                 [--no-fonts] [--no-fetch]
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
python3 - "${ROOT}" "$@" <<'PYEOF'
import hashlib, json, os, pathlib, shutil, subprocess, sys, tarfile

USAGE = """export-mirror.sh — build one flat AuriType asset mirror directory/tarball

Usage:
  bash scripts/export-mirror.sh [--out <dir>] [--tar-zst[=<file>]] [--tar[=<file>]]
                                [--with-packages=none|deb|rpm|all] [--no-model]
                                [--no-fonts] [--no-fetch]

  --out <dir>            Directory mode (default): write the flat mirror to
                         <dir> (default: dist/mirror). Files are hardlinked
                         when possible, so this costs no extra disk space
                         for assets already on this machine.
  --tar-zst[=<file>]     Single-archive mode: auritype-assets.tar.zst
                         (default: dist/auritype-assets.tar.zst).
  --tar[=<file>]         Single-archive mode, uncompressed tar.
  --with-packages=...    Also collect already-built upstream .deb/.rpm from
                         sibling dist/ trees (default: none). Nothing is built.
  --no-model             Skip the optional 4M rerank model.
  --no-fonts             Skip the PuHuiTi panel fonts (sibling ibus-auritype).
  --no-fetch             Never download; fail if a required asset is absent.

Environment: IBUS_SRC / LIBAURI_SRC / AURITYPE_DATA_SRC override the sibling
checkout locations; AURI_MIRROR & friends apply to any fetching step.
"""

root = pathlib.Path(sys.argv[1])
args = sys.argv[2:]
out_dir = root / "dist" / "mirror"
archive = None  # (path, kind) kind in {"zst", "tar"}
with_packages = "none"
want_model = True
want_fonts = True
no_fetch = False

i = 0
while i < len(args):
    a = args[i]
    if a in ("-h", "--help"):
        print(USAGE)
        sys.exit(0)
    elif a == "--out":
        i += 1
        if i >= len(args):
            sys.exit("ERROR: --out requires a directory")
        out_dir = pathlib.Path(args[i])
    elif a == "--tar-zst":
        archive = (root / "dist" / "auritype-assets.tar.zst", "zst")
    elif a.startswith("--tar-zst="):
        archive = (pathlib.Path(a.split("=", 1)[1]), "zst")
    elif a == "--tar":
        archive = (root / "dist" / "auritype-assets.tar", "tar")
    elif a.startswith("--tar="):
        archive = (pathlib.Path(a.split("=", 1)[1]), "tar")
    elif a.startswith("--with-packages="):
        with_packages = a.split("=", 1)[1]
        if with_packages not in ("none", "deb", "rpm", "all"):
            sys.exit(f"ERROR: --with-packages must be none|deb|rpm|all, got {with_packages!r}")
    elif a == "--no-model":
        want_model = False
    elif a == "--no-fonts":
        want_fonts = False
    elif a == "--no-fetch":
        no_fetch = True
    else:
        sys.exit(f"ERROR: unknown arg: {a}\n\n{USAGE}")
    i += 1

data = json.loads((root / "data-manifest.json").read_text(encoding="utf-8"))
stage_root = pathlib.Path(os.environ.get("AURI_DATA_STAGE") or root)


def sha256_file(p: pathlib.Path) -> str:
    h = hashlib.sha256()
    with p.open("rb") as f:
        for chunk in iter(lambda: f.read(1 << 20), b""):
            h.update(chunk)
    return h.hexdigest()


def sibling(env_var: str, default_rel: str) -> pathlib.Path:
    raw = os.environ.get(env_var, "")
    if raw:
        return pathlib.Path(raw)
    return (root / default_rel).resolve()


ibus_src = sibling("IBUS_SRC", "../ibus-auritype")
libauri_src = sibling("LIBAURI_SRC", "../libauri")
data_src = sibling("AURITYPE_DATA_SRC", ".")

# ---------------------------------------------------------------------------
# Collect (and if needed fetch) the canonical local assets.
# ---------------------------------------------------------------------------
lexicons = data["profiles"]["full"]["lexicons"]
missing = []
for name, item in lexicons.items():
    seg = stage_root / "lexicons" / name / "segments" / "base-1.alx"
    if not (seg.is_file() and sha256_file(seg) == item["raw_sha256"]):
        missing.append(f"lexicon {name}")
model_item = data["models"]["auri-rerank-4m"]
model_seg = stage_root / "models" / "auri-rerank-4m.safetensors"
if want_model and not (model_seg.is_file() and sha256_file(model_seg) == model_item["sha256"]):
    missing.append("model-4m")

if missing and not no_fetch:
    print(f"== Fetching missing assets ({', '.join(missing)}) via scripts/fetch-data.sh ==")
    subprocess.run([str(root / "scripts" / "fetch-data.sh"), "--out", str(stage_root)],
                   check=True)
    missing = []
    for name, item in lexicons.items():
        seg = stage_root / "lexicons" / name / "segments" / "base-1.alx"
        if not (seg.is_file() and sha256_file(seg) == item["raw_sha256"]):
            missing.append(f"lexicon {name}")
    if want_model and not (model_seg.is_file() and sha256_file(model_seg) == model_item["sha256"]):
        missing.append("model-4m")
if missing:
    sys.exit("ERROR: missing assets and --no-fetch given (or fetch failed): "
             + ", ".join(missing) + "\nRun: make fetch")

# Fonts: sibling ibus-auritype checkout owns SHA256SUMS + the .ttf files.
fonts = []  # (sha256, basename, source path)
if want_fonts:
    font_dir = ibus_src / "panel" / "data" / "fonts"
    sums = font_dir / "SHA256SUMS"
    if not sums.is_file():
        print(f"WARN fonts: no ibus-auritype checkout at {ibus_src} (set IBUS_SRC); skipping fonts",
              file=sys.stderr)
    else:
        want = []
        for line in sums.read_text(encoding="utf-8").splitlines():
            parts = line.split()
            if len(parts) >= 2:
                want.append((parts[0], parts[1].lstrip("*")))
        absent = [(s, n) for s, n in want
                  if not ((font_dir / n).is_file() and sha256_file(font_dir / n) == s)]
        if absent and not no_fetch and (ibus_src / "scripts" / "fetch-fonts.sh").is_file():
            print("== Fetching missing panel fonts via sibling fetch-fonts.sh ==")
            subprocess.run([str(ibus_src / "scripts" / "fetch-fonts.sh")], check=True)
            absent = [(s, n) for s, n in want
                      if not ((font_dir / n).is_file() and sha256_file(font_dir / n) == s)]
        for sha, name in want:
            src = font_dir / name
            if src.is_file() and sha256_file(src) == sha:
                fonts.append((sha, name, src))
            elif absent:
                print(f"WARN fonts: {name} unavailable locally; skipped "
                      f"(mirror incomplete for panel fonts)", file=sys.stderr)

# Optional pinned upstream packages: collect, never build.
packages = []  # (basename, source path)
if with_packages != "none":
    def excluded(name: str) -> bool:
        return ("-debuginfo-" in name or "-debugsource-" in name
                or name.endswith(".src.rpm"))

    search = []  # (dir, suffix); upstream repos only (libauri + this repo) —
    # the ibus frontend's own packages are not assets for AURI_MIRROR.
    for repo in (libauri_src, data_src):
        if repo == data_src:
            repo = root
        if with_packages in ("deb", "all"):
            search += [(repo / "dist" / "packages", ".deb"), (repo / "dist", ".deb")]
        if with_packages in ("rpm", "all"):
            search += [(repo / "dist" / "rpms", ".rpm"),
                       (repo / "dist" / "packages", ".rpm"), (repo / "dist", ".rpm")]
    seen = set()
    for d, suffix in search:
        if not d.is_dir():
            continue
        for f in sorted(d.iterdir()):
            if f.is_file() and f.suffix == suffix and not excluded(f.name) and f.name not in seen:
                seen.add(f.name)
                packages.append((f.name, f))
    if not packages:
        print(f"WARN --with-packages={with_packages}: no packages found under sibling dist/ trees",
              file=sys.stderr)

# ---------------------------------------------------------------------------
# Stage the flat mirror: every file by basename in one directory.
# ---------------------------------------------------------------------------
staging_is_tmp = archive is not None
if staging_is_tmp:
    import tempfile
    stage = pathlib.Path(tempfile.mkdtemp(prefix="auri-mirror-"))
else:
    stage = out_dir
    stage.mkdir(parents=True, exist_ok=True)

# (exported name, source path, expected sha256 or None)
exports = []
for name, item in lexicons.items():
    exports.append((f"{name}-base-1.alx",
                    stage_root / "lexicons" / name / "segments" / "base-1.alx",
                    item["raw_sha256"]))
    exports.append((f"{name}-manifest.json",
                    root / "lexicons" / name / "manifest.json", None))
if want_model:
    exports.append((pathlib.PurePosixPath(model_item["path"]).name, model_seg, model_item["sha256"]))
for sha, name, src in fonts:
    exports.append((name, src, sha))
for name, src in packages:
    exports.append((name, src, None))
exports.append(("data-manifest.json", root / "data-manifest.json", None))

def link_or_copy(src: pathlib.Path, dst: pathlib.Path) -> None:
    if dst.exists() or dst.is_symlink():
        dst.unlink()
    try:
        os.link(src, dst)
    except OSError:
        shutil.copy2(src, dst)

lines = []
total = 0
try:
    for name, src, expect in exports:
        dst = stage / name
        link_or_copy(src, dst)
        got = sha256_file(dst)
        if expect and got != expect:
            sys.exit(f"ERROR: exported {name} SHA-256 mismatch: {got} != {expect}")
        lines.append(f"{got}  {name}")
        total += dst.stat().st_size
        print(f"  OK  {name} ({dst.stat().st_size >> 20} MiB)")

    (stage / "SHA256SUMS").write_text("\n".join(sorted(lines, key=lambda l: l.split("  ", 1)[1])) + "\n",
                                      encoding="utf-8")
    (stage / "README-MIRROR.txt").write_text(
        "AuriType flat asset mirror — every file by basename in this one directory.\n"
        "Serve it over HTTP(S) or use it as a local directory, then in any repo:\n\n"
        "  AURI_MIRROR=<this directory or its URL> make fetch\n"
        "  AURI_MIRROR=<this directory or its URL> make bundle-deb   # ibus-auritype, optional\n\n"
        "Contents: raw lexicon segments + tracked manifests, 4M model (if\n"
        "included), PuHuiTi panel fonts (if included), pinned packages (if\n"
        "included), data-manifest.json and SHA256SUMS for all of the above.\n"
        "Regenerate with auritype-data: bash scripts/export-mirror.sh\n",
        encoding="utf-8")

    if staging_is_tmp:
        arc_path, kind = archive
        arc_path.parent.mkdir(parents=True, exist_ok=True)
        if arc_path.exists():
            arc_path.unlink()
        if kind == "zst":
            if shutil.which("zstd"):
                subprocess.run(["tar", "-I", "zstd -7 -q", "-cf", str(arc_path),
                                "-C", str(stage), "."], check=True)
            else:
                print("WARN zstd not found; writing gzip tar instead", file=sys.stderr)
                arc_path = arc_path.with_suffix(".tar.gz")
                subprocess.run(["tar", "-czf", str(arc_path), "-C", str(stage), "."], check=True)
        else:
            with tarfile.open(arc_path, "w") as tf:
                for p in sorted(stage.iterdir()):
                    tf.add(p, arcname=p.name)
        print(f"\nOK  {len(exports) + 2} files ({total >> 20} MiB uncompressed) -> {arc_path}")
        print("    Extract anywhere, then: AURI_MIRROR=<extracted dir> make fetch")
    else:
        print(f"\nOK  {len(exports) + 2} files ({total >> 20} MiB) in {stage}")
        print("    Use it directly:  AURI_MIRROR=<that dir or its URL> make fetch")
        print("    Or serve/mount/copy this one directory — nothing else to arrange.")
finally:
    if staging_is_tmp:
        shutil.rmtree(stage, ignore_errors=True)
PYEOF
