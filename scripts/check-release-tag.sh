#!/usr/bin/env bash
# Fail when a data-package tag does not match the date in repo-root VERSION.
# VERSION is YYYY.MM.DD-N; the package tag is data-vYYYYMMDD (revision omitted).
# Usage: bash scripts/check-release-tag.sh [tag]
# With no argument, reads GITHUB_REF / GITHUB_REF_NAME. Non-tag refs succeed.
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
tag="${1:-}"

if [ -z "${tag}" ]; then
  if [[ "${GITHUB_REF:-}" != refs/tags/* ]]; then
    echo "OK  not a tag ref; skip release-tag check"
    exit 0
  fi
  tag="${GITHUB_REF_NAME:?GITHUB_REF_NAME is required for a tag ref}"
fi

version="$(tr -d '[:space:]' < "${ROOT}/VERSION")"
date_part="${version%%-*}"
expected="data-v${date_part//./}"
if [ "${tag}" != "${expected}" ]; then
  echo "ERROR: release tag ${tag} != ${expected} (VERSION=${version})" >&2
  echo "  Package tags are data-vYYYYMMDD and must match the VERSION date." >&2
  exit 1
fi
echo "OK  tag ${tag} matches VERSION date ${date_part}"
