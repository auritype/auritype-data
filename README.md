# auritype-data

Cross-platform static lexicons and on-device model assets for the AuriType IME ecosystem
(`ibus-auritype`, `fcitx5-auritype`, `android-auritype`, `ios-auritype`, `windows-auritype`).

Large binary artifacts (`.alx`, `.alx.zst`, `.safetensors`) are **never committed to Git**.
This repository tracks only manifests, licenses, packaging recipes, and `data-manifest.json`;
binaries are distributed via GitHub Releases and mirrorable via `AURI_DATA_MIRROR`.

## Licenses (DFSG / Distro Separation)

| Artifact / Package | License | DFSG-Free | Upstream |
| --- | --- | --- | --- |
| `auritype-pinyin-data` (`pinyin-base-1.alx`) | **CC-BY-4.0** | Yes | [rime-wanxiang](https://github.com/amzxyz/rime-wanxiang) |
| `auritype-wubi-data` (`wubi86` / `wubi98`) | **GPL-3.0-only** / **UNLICENSE** | Yes | rime-frost / 98wubi-tables |
| `auritype-model-4m` (`auri-rerank-4m`) | **LicenseRef-AuriRerank-Model** | No (`Recommends` only) | See `models/auri-rerank-4m/NOTICE` |

## Development install (deb and rpm hosts)

Prerequisites: `make fetch` needs `python3`, `curl` and `zstd`
(`sudo apt install python3 curl zstd`). Building packages additionally needs
`build-essential debhelper dpkg-dev` for `.deb` (`make debs`) or Docker /
`rpm-build` for `.rpm` (`make rpms`).

`make fetch` downloads the binaries. `sudo make install` copies them to
`/usr/share/auritype/{lexicons,models}`. That is the same tree the `.deb` and
`.rpm` packages install; the package format is not a prerequisite for developing.

```bash
make fetch
sudo make install

# Mainland China / intranet HTTP mirror or a local offline directory
AURI_DATA_MIRROR=file:///mnt/usb/auritype-data make fetch
sudo make install
```

Set `AURI_MIRROR` once instead of per-repo mirrors (specific variables such
as `AURI_DATA_MIRROR` still take precedence). The preferred layout is **flat**:
one directory/URL holding every asset from every repo by basename. Release
layout (`<mirror>/<tag>/…`) and the org layout
(`<mirror>/auritype-data/releases/download/<tag>/…`) are tried as fallbacks,
and lexicon `manifest.json` files come from this repo, so a mirror only needs
the binaries themselves.

Build such a directory (or a single archive of it) from whatever is already
on the machine — hardlinked, with a merged `SHA256SUMS` — then copy/serve it
anywhere and point all repos at it:

```bash
make export-mirror                                   # -> dist/mirror/
make export-mirror TAR=zst                           # -> dist/auritype-assets.tar.zst
export AURI_MIRROR=/mnt/usb/auritype-assets          # or https://your-host/auritype/
make fetch                                           # here, in libauri, in ibus-auritype
```

Verified blobs are cached by SHA-256 under
`${AURI_CACHE_DIR:-~/.cache/auritype}/sha256/`, shared with `libauri`'s
lexicon fetcher, so each asset is downloaded only once.
