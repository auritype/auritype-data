# 发布 auritype-data

两类 Release，不要混用：

| tag | 内容 | 谁消费 |
|---|---|---|
| `lexicons-vYYYYMMDD` | 原始 `.alx` / manifest / LICENSE | 运行时 fetch、data-manifest |
| `model-4m-vX.Y.Z` | `.safetensors` + LICENSE/NOTICE | 运行时 fetch、data-manifest |
| `data-vYYYYMMDD` | 打包好的 `.deb` / `.rpm` + `SHA256SUMS` | ibus bundle 拉取 |

原始资产 Release 必须自带 `SHA256SUMS`（覆盖该 Release 的每一个文件）。
数据包只从 `data-v*` 发布；推 `lexicons-v*` / `model-4m-v*` **不会**再触发打包 workflow。

## 数据包步骤

1. `bash scripts/set-version.sh YYYY.MM.DD-N "变更说明"`。
2. `make validate && make fetch && make debs`，RPM 在有 rpmbuild 的环境
   `make rpms`，然后 `bash scripts/verify-packages.sh dist`。
3. 确认 `main` CI 绿。打 tag `data-vYYYYMMDD`（日期与 VERSION 的日期一致）并推送。
   日期不一致时，打包 workflow 在构建前失败。
4. workflow 会 fetch 已发布的词库/模型、打包、校验内容哈希、上传 Release。
5. 通知 ibus 更新 `AURITYPE_DATA_PACKAGES_TAG` 与 `AURITYPE_DATA_DEB_VERSION`。

词库或模型内容变更时，先发新的 `lexicons-v*` / `model-4m-v*`（含 SHA256SUMS），
更新 `data-manifest.json`，再发新的 `data-v*`。

## 签名、SBOM 与 attestation

数据包 workflow 会为每个 `data-v*` Release 生成
`auritype-data-sbom.spdx.json`，用 `RELEASE_SIGNING_KEY` secret 对
`SHA256SUMS` 做 SSH 签名（`SHA256SUMS.sig`，命名空间
`auritype-releases`），并为全部资产生成 build-provenance attestation。
验证方法见根目录 `SIGNING.md`。

手工发布的 `lexicons-v*` / `model-4m-v*` Release 同样要带
`SHA256SUMS.sig`：`SHA256SUMS` 生成后用项目 release-signing 私钥
（Ed25519）以命名空间 `auritype-releases` 签名，连同 `.sig` 一起上传。

## tag 命名（决策记录）

数据包 tag 用 `data-vYYYYMMDD`（与 VERSION 日期部分对应），词库/模型
原始资产 tag 用 `lexicons-vYYYYMMDD` / `model-4m-vX.Y.Z`，各司其职，
不再调整。已发布的 tag 视为不可变。
