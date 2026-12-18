# auritype-data: fetch and install lexicons + optional 4M model.
# The same files land in /usr/share/auritype whether the host uses deb or rpm.
# Release packaging (scripts/build-debs.sh, packaging/rpm) is separate.

SHELL := /bin/bash
.SHELLFLAGS := -eu -o pipefail -c

ROOT   := $(abspath $(dir $(lastword $(MAKEFILE_LIST))))
STAGE  ?= $(ROOT)
PREFIX ?= /usr
# Flat-mirror export: MIRROR_OUT=dir (directory mode) or TAR=zst|tar (single archive)
MIRROR_OUT ?= $(ROOT)/dist/mirror
# Lexicon build root (libauri OUT=) consumed by stage-lexicons
BUILD_OUT ?= $(ROOT)/../libauri/data/lexicons

.DEFAULT_GOAL := help

.PHONY: help fetch install debs rpms check-version validate export-mirror stage-lexicons clean distclean

help:
	@echo "Usage: make [target]"
	@echo ""
	@echo "  fetch         Download lexicons and the optional 4M model into lexicons/ and models/"
	@echo "                Override the source with AURI_DATA_MIRROR (URL or file:// directory),"
	@echo "                or one flat AURI_MIRROR directory holding every asset by basename."
	@echo "  export-mirror Build one flat mirror dir (MIRROR_OUT=$(MIRROR_OUT)) for AURI_MIRROR:"
	@echo "                lexicons+model+fonts by basename + SHA256SUMS (hardlinked)."
	@echo "                Single archive instead: make export-mirror TAR=zst (or TAR=tar)."
	@echo "  install       Copy fetched files to \$$PREFIX/share/auritype (sudo make install)."
	@echo "  debs          Build auritype-*-data and auritype-model-4m .deb into dist/packages"
	@echo "  rpms          Build the same packages as .rpm into dist/rpms"
	@echo "  check-version Verify VERSION <-> packaging/debian/changelog"
	@echo "  validate      Validate data-manifest.json + lexicon/model metadata (CI, no network)"
	@echo "  clean         Remove dist/ build outputs (packages, mirror, release assets)"
	@echo "  distclean     clean + remove fetched stage binaries (fresh-clone state)"
	@echo "  stage-lexicons Stage a libauri lexicon build (BUILD_OUT=...) into lexicons/:"
	@echo "                refresh manifest hashes + .alx.zst, assemble dist/release-assets/<tag>/"
	@echo ""
	@echo "Development install and release packages use the same files."

check-version:
	bash "$(ROOT)/scripts/check-version.sh"

validate: check-version
	bash "$(ROOT)/scripts/validate-data.sh"

# clean: build outputs only (dist/). distclean: also drop fetched stage
# binaries so the tree matches a fresh clone (tracked manifests/licenses stay).
clean:
	rm -rf "$(ROOT)/dist"
	find "$(ROOT)/scripts" -type d -name __pycache__ -prune -exec rm -rf {} +

distclean: clean
	rm -f $(ROOT)/lexicons/*/segments/*.alx $(ROOT)/lexicons/*/segments/*.alx.zst $(ROOT)/models/*.safetensors

# Maintainer publish step: libauri build root -> this repo's stage + release assets.
stage-lexicons:
	bash "$(ROOT)/scripts/stage-lexicons.sh" "$(BUILD_OUT)"

fetch:
	bash "$(ROOT)/scripts/fetch-data.sh" --out "$(STAGE)"

# One flat directory (or single .tar.zst) holding every asset by basename,
# ready to serve/copy and point AURI_MIRROR at from any repo.
export-mirror:
	@if [ "$(TAR)" = "zst" ]; then \
	  bash "$(ROOT)/scripts/export-mirror.sh" --tar-zst; \
	elif [ "$(TAR)" = "tar" ]; then \
	  bash "$(ROOT)/scripts/export-mirror.sh" --tar; \
	else \
	  bash "$(ROOT)/scripts/export-mirror.sh" --out "$(MIRROR_OUT)"; \
	fi

install:
	PREFIX="$(PREFIX)" DESTDIR="$(DESTDIR)" bash "$(ROOT)/scripts/install-data.sh" "$(STAGE)"

debs: check-version
	@test -f "$(STAGE)/lexicons/pinyin/segments/base-1.alx" \
	  || { echo "ERROR: missing $(STAGE)/lexicons/pinyin/segments/base-1.alx. Run 'make fetch' first." >&2; exit 1; }
	bash "$(ROOT)/scripts/build-debs.sh" "$(STAGE)" "$(ROOT)/dist/packages"

rpms: check-version
	@test -f "$(STAGE)/lexicons/pinyin/segments/base-1.alx" \
	  || { echo "ERROR: missing $(STAGE)/lexicons/pinyin/segments/base-1.alx. Run 'make fetch' first." >&2; exit 1; }
	bash "$(ROOT)/scripts/build-rpms.sh" "$(STAGE)" "$(ROOT)/dist/rpms"
