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

## Fetching Assets (Mirror & Air-Gap Friendly)

```bash
# Default: GitHub Releases (zstd compressed)
bash scripts/fetch-data.sh --out ./downloaded

# Mainland China / intranet HTTP mirror or local offline directory
AURI_DATA_MIRROR=file:///mnt/usb/auritype-data bash scripts/fetch-data.sh --out ./downloaded
```
