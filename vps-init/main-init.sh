#!/bin/sh
set -eu

DEFAULT_BASE_URL="https://zsh.ee/vps-init"
ARCHIVE_SHA256=""
BASE_URL="${VPS_INIT_BASE_URL:-${DEFAULT_BASE_URL}}"

script_dir=""
if [ -z "$ARCHIVE_SHA256" ] && [ -f "$0" ]; then
  script_dir=$(CDPATH= cd "$(dirname "$0")" 2>/dev/null && pwd || true)
fi
if [ -n "${script_dir}" ] && [ -f "${script_dir}/runner-init.sh" ]; then
  exec bash "${script_dir}/runner-init.sh" "$@"
fi

for tool in bash curl tar gzip sha256sum; do
  if ! command -v "$tool" >/dev/null 2>&1; then
    printf '  [错误] 缺少 %s，无法启动 VPS 初始化。\n' "$tool" >&2
    exit 1
  fi
done

if ! (: </dev/tty) 2>/dev/null; then
  printf '  [错误] 需要交互终端，请在 VPS 的 SSH 会话中运行。\n' >&2
  exit 1
fi

tmp_dir=$(mktemp -d "${TMPDIR:-/tmp}/vps-init.XXXXXX")
cleanup() {
  if [ -n "${tmp_dir:-}" ] && [ -d "${tmp_dir}" ]; then
    rm -rf -- "${tmp_dir}"
  fi
}
trap cleanup EXIT
trap 'exit 1' HUP INT TERM

archive="${tmp_dir}/vps-init.tar.gz"
printf '  · 正在下载 VPS 初始化脚本…\n' >&2
curl -fsSL --retry 2 --connect-timeout 15 "${BASE_URL%/}/vps-init.tar.gz" -o "${archive}"
if [ -n "$ARCHIVE_SHA256" ]; then
  if ! printf '%s  %s\n' "$ARCHIVE_SHA256" "$archive" | sha256sum -c - >/dev/null; then
    printf '  [错误] 初始化包 SHA256 校验失败，请重新运行域名命令。\n' >&2
    exit 1
  fi
fi
tar -xzf "${archive}" -C "${tmp_dir}"

runner="${tmp_dir}/vps-init/runner-init.sh"
if [ ! -f "${runner}" ]; then
  printf '  [错误] 初始化包中缺少 runner-init.sh。\n' >&2
  exit 1
fi

bash "${runner}" "$@" </dev/tty
