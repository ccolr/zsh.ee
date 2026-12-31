#!/usr/bin/env bash
set -Eeuo pipefail

PROJECT_DIR="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/.." && pwd)"
OUTPUT_DIR="${PROJECT_DIR}/public"
SOURCE_DIR="${PROJECT_DIR}/vps-init"

sh -n "$SOURCE_DIR/main-init.sh"
for script in "$SOURCE_DIR"/*-init.sh "$SOURCE_DIR"/lib/*.sh; do
  bash -n "$script"
done

if [[ -e "${OUTPUT_DIR}" ]] && [[ ! -f "${OUTPUT_DIR}/.vps-init-build-output" ]]; then
  printf '拒绝覆盖不是由本脚本生成的目录: %s\n' "${OUTPUT_DIR}" >&2
  exit 1
fi

rm -rf -- "${OUTPUT_DIR}/vps-init"
mkdir -p "${OUTPUT_DIR}/vps-init"
touch "${OUTPUT_DIR}/.vps-init-build-output"

archive="$OUTPUT_DIR/vps-init/vps-init.tar.gz"
COPYFILE_DISABLE=1 tar -C "$PROJECT_DIR" --exclude='.DS_Store' -czf "$archive" vps-init
checksum="$(sha256sum "$archive" | awk '{print $1}')"
[[ "$checksum" =~ ^[0-9a-f]{64}$ ]]

base_url=https://zsh.ee/vps-init
if [[ "${VERCEL_ENV:-}" == preview && "${VERCEL_URL:-}" =~ ^[a-zA-Z0-9.-]+$ ]]; then
  base_url="https://$VERCEL_URL/vps-init"
fi

# 两个入口指向本次构建的同一份发布包。
sed -e "s|^DEFAULT_BASE_URL=.*|DEFAULT_BASE_URL=\"$base_url\"|" \
    -e "s|^ARCHIVE_SHA256=.*|ARCHIVE_SHA256=\"$checksum\"|" \
    "$SOURCE_DIR/main-init.sh" > "$OUTPUT_DIR/vps-init.sh"
sh -n "$OUTPUT_DIR/vps-init.sh"
cp "$OUTPUT_DIR/vps-init.sh" "$OUTPUT_DIR/vps-init/main-init.sh"

if [[ -d "${PROJECT_DIR}/SurgeModules" ]]; then
  mkdir -p "${OUTPUT_DIR}/SurgeModules"
  cp -R "${PROJECT_DIR}/SurgeModules/." "${OUTPUT_DIR}/SurgeModules/"
fi

printf 'Vercel 静态输出已生成: %s\n' "${OUTPUT_DIR}"
