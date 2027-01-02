#!/usr/bin/env bash
set -Eeuo pipefail

SCRIPT_DIR="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)"
source "$SCRIPT_DIR/lib/common.sh"
source "$SCRIPT_DIR/lib/services.sh"

require_root
show_module
require_role
source /etc/os-release
case "$ID:${VERSION_CODENAME:-}" in
  debian:bookworm|debian:trixie|ubuntu:*) ;;
  *) die 'Nginx 官方源仅配置 Debian 12/13 和 Ubuntu' ;;
esac

apt_install ca-certificates curl
if package_installed nginx; then
  skip 'Nginx 已安装'
else
  repo="https://nginx.org/packages/$ID"
  if allow_write /usr/share/keyrings/nginx.asc; then
    curl -fsSL https://nginx.org/keys/nginx_signing.key -o /usr/share/keyrings/nginx.asc
    chmod 0644 /usr/share/keyrings/nginx.asc
  fi
  if allow_write /etc/apt/sources.list.d/nginx.list; then
    printf 'deb [signed-by=/usr/share/keyrings/nginx.asc] %s %s nginx\n' \
      "$repo" "$VERSION_CODENAME" > /etc/apt/sources.list.d/nginx.list
  fi
  if allow_write /etc/apt/preferences.d/99nginx; then
    printf 'Package: nginx\nPin: origin nginx.org\nPin-Priority: 900\n' > /etc/apt/preferences.d/99nginx
  fi
  log '正在更新 Nginx 官方源…'
  quiet_apt update
  VPS_INIT_APT_UPDATED=1
  policy="$(LC_ALL=C apt-cache policy nginx)"
  candidate="$(awk '$1=="Candidate:" {print $2}' <<< "$policy")"
  apt-cache madison nginx | awk -v version="$candidate" -v repo="$repo" '
    $3 == version && $5 == repo {found=1} END {exit !found}
  ' || die 'nginx 候选版本不在官方源，已停止安装'
  log "正在安装 Nginx $candidate  ·  $repo"
  install_stopped nginx apt_install -o Dpkg::Options::=--force-confold "nginx=$candidate"
fi
if [[ -f /etc/nginx/conf.d/default.conf && ! -e /etc/nginx/conf.d/default.conf.disabled ]] &&
    confirm '是否禁用已有的 Nginx default.conf？'; then
  mv -n /etc/nginx/conf.d/default.conf /etc/nginx/conf.d/default.conf.disabled
fi

src="$CONFIG_DIR/nginx"
install_config "$src/nginx.conf" /etc/nginx/nginx.conf
sni=stream-conf.d/443-sni.conf
if allow_write "/etc/nginx/$sni"; then
  install -D -m 0644 "$src/$sni" "/etc/nginx/$sni"
  if [[ "$VPS_ROLE" == exit ]]; then
    sed -i -e 's/^    listen 443 fastopen=256;$/    listen 8443 fastopen=256;/' \
           -e 's/^    listen \[::\]:443 fastopen=256;$/    listen [::]:8443 fastopen=256;/' \
           "/etc/nginx/$sni"
  fi
fi

if [[ "$VPS_ROLE" == line ]]; then
  install_config "$src/conf.d/default-deny.conf" /etc/nginx/conf.d/default-deny.conf
  install_config "$src/snippets/eva-headers.conf" /etc/nginx/snippets/eva-headers.conf
  for site in evacm AniGallery; do
    for file in main.conf custom.eva.cm.conf custom.cco.moe.conf; do
      install_config "$src/$site/$file" "/etc/nginx/templates/$site/$file"
    done
  done
  install_config "$src/evacm/main.conf" /etc/nginx/conf.d/main.conf
  for file in custom.eva.cm.conf custom.cco.moe.conf; do
    install_config "$src/evacm/$file" "/etc/nginx/snippets/$file"
  done
  log '两个版本均在 /etc/nginx/templates/ 中'
fi
log 'Nginx 配置目录 /etc/nginx'
