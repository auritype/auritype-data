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
4. workflow 会 fetch 已发布的词库/模型、打包、校验内容哈希、上传 Release。
5. 通知 ibus 更新 `AURITYPE_DATA_PACKAGES_TAG` 与 `AURITYPE_DATA_DEB_VERSION`。

词库或模型内容变更时，先发新的 `lexicons-v*` / `model-4m-v*`（含 SHA256SUMS），
更新 `data-manifest.json`，再发新的 `data-v*`。
