Name:           auritype-data
Version:        %{?pkg_version}%{!?pkg_version:2026.12.02}
Release:        %{?pkg_release}%{!?pkg_release:1}%{?dist}
Summary:        Static lexicons and optional 4M neural weights for AuriType
License:        CC-BY-4.0 AND GPL-3.0-only AND Unlicense AND LicenseRef-AuriRerank-Model
URL:            https://github.com/auritype/auritype-data
BuildArch:      noarch

%description
Platform-independent AURILEX lexicons and optional 4M neural rerank weights.

# NOTE: the data packages intentionally do not depend on libauri1. Engine
# compatibility is expressed by data-manifest.json (min_libauri_version) and
# enforced by frontends, so the same data packages serve every platform.

%package -n auritype-pinyin-data
Summary:        Static Pinyin lexicon data for AuriType (AURILEX)
License:        CC-BY-4.0

%description -n auritype-pinyin-data
Memory-mapped read-only Pinyin lexicon segment derived from rime-wanxiang.

%package -n auritype-wubi-data
Summary:        Static Wubi 86/98 lexicon data for AuriType (AURILEX)
License:        GPL-3.0-only AND Unlicense

%description -n auritype-wubi-data
Memory-mapped read-only Wubi 86 and Wubi 98 lexicon segments.

%package -n auritype-model-4m
Summary:        Optional on-device 4M neural rerank weights for AuriType
License:        LicenseRef-AuriRerank-Model

%description -n auritype-model-4m
Quantized int8 safetensors weights for synchronous candidate noise filtering.

%install
SRC_ROOT="${AURI_SRC_ROOT:-%{_builddir}}"
STAGE="${AURI_DATA_STAGE:-${SRC_ROOT}}"
for space in pinyin wubi86 wubi98; do
  man="${STAGE}/lexicons/${space}/manifest.json"
  test -f "${man}" || { echo "ERROR: missing ${man}" >&2; exit 1; }
  seg="$(sed -n 's/.*"path": *"\([^"]*\)".*/\1/p' "${man}" | head -n1)"
  sha="$(sed -n 's/.*"sha256": *"\([0-9a-f]*\)".*/\1/p' "${man}" | head -n1)"
  test -n "${seg}" && test -n "${sha}" || { echo "ERROR: ${space} manifest has no usable segment" >&2; exit 1; }
  test -f "${STAGE}/lexicons/${space}/${seg}" || { echo "ERROR: missing ${STAGE}/lexicons/${space}/${seg}" >&2; exit 1; }
  echo "${sha}  ${STAGE}/lexicons/${space}/${seg}" | sha256sum -c --quiet -
  install -D -m 644 "${man}" \
    "%{buildroot}/usr/share/auritype/lexicons/${space}/manifest.json"
  install -D -m 644 "${STAGE}/lexicons/${space}/${seg}" \
    "%{buildroot}/usr/share/auritype/lexicons/${space}/${seg}"
done
install -D -m 644 "${STAGE}/models/auri-rerank-4m.safetensors" \
  "%{buildroot}/usr/share/auritype/models/auri-rerank-4m.safetensors"
install -D -m 644 "${SRC_ROOT}/models/auri-rerank-4m/LICENSE" \
  "%{buildroot}/usr/share/auritype/models/auri-rerank-4m.LICENSE"
install -D -m 644 "${SRC_ROOT}/models/auri-rerank-4m/NOTICE" \
  "%{buildroot}/usr/share/auritype/models/auri-rerank-4m.NOTICE"

%files -n auritype-pinyin-data
/usr/share/auritype/lexicons/pinyin

%files -n auritype-wubi-data
/usr/share/auritype/lexicons/wubi86
/usr/share/auritype/lexicons/wubi98

%files -n auritype-model-4m
/usr/share/auritype/models/auri-rerank-4m.safetensors
/usr/share/auritype/models/auri-rerank-4m.LICENSE
/usr/share/auritype/models/auri-rerank-4m.NOTICE

%changelog
* Sat Dec 19 2026 AuriType Group <dev@auritype.com> - 2026.12.19-1
- Publish packaged deb/rpm on a dedicated data-v release with SHA256SUMS; package workflow no longer triggers from lexicons/model tags.
