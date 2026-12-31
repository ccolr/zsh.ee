#!/usr/bin/env bash
set -Eeuo pipefail

SCRIPT_DIR="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)"
source "$SCRIPT_DIR/lib/common.sh"
source "$SCRIPT_DIR/lib/services.sh"

require_root
require_role
source /etc/os-release
case "$ID:${VERSION_CODENAME:-}" in
  debian:bookworm|debian:trixie|ubuntu:*) ;;
  *) die 'Nginx 官方源仅配置 Debian 12/13 和 Ubuntu' ;;
esac

apt_install ca-certificates curl
repo="https://nginx.org/packages/$ID"
curl -fsSL https://nginx.org/keys/nginx_signing.key -o /usr/share/keyrings/nginx.asc
chmod 0644 /usr/share/keyrings/nginx.asc
printf 'deb [signed-by=/usr/share/keyrings/nginx.asc] %s %s nginx\n' \
  "$repo" "$VERSION_CODENAME" > /etc/apt/sources.list.d/nginx.list
printf 'Package: nginx\nPin: origin nginx.org\nPin-Priority: 900\n' > /etc/apt/preferences.d/99nginx
apt-get update
policy="$(LC_ALL=C apt-cache policy nginx)"
printf '%s\n' "$policy"
candidate="$(awk '$1=="Candidate:" {print $2}' <<< "$policy")"
apt-cache madison nginx | awk -v version="$candidate" -v repo="$repo" '
  $3 == version && $5 == repo {found=1} END {exit !found}
' || die 'nginx 候选版本不在官方源，已停止安装'
install_stopped nginx apt_install -o Dpkg::Options::=--force-confold "nginx=$candidate"

if [[ -f /etc/nginx/conf.d/default.conf ]]; then
  mv -n /etc/nginx/conf.d/default.conf /etc/nginx/conf.d/default.conf.disabled
fi

src="$CONFIG_DIR/nginx"
install_config "$src/nginx.conf" /etc/nginx/nginx.conf
sni=stream-conf.d/443-sni.conf
install_config "$src/$sni" "/etc/nginx/$sni"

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
  log '默认放置 evacm，两个版本均在 /etc/nginx/templates/ 中'
else
  sed -i -e 's/^    listen 443 fastopen=256;$/    listen 8443 fastopen=256;/' \
         -e 's/^    listen \[::\]:443 fastopen=256;$/    listen [::]:8443 fastopen=256;/' \
         "/etc/nginx/$sni"
fi
log 'Nginx 已停止并禁用自启，模板已写入 /etc/nginx'
