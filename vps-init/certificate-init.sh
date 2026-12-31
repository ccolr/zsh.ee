#!/usr/bin/env bash
set -Eeuo pipefail
set +x

SCRIPT_DIR="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)"
source "$SCRIPT_DIR/lib/common.sh"

public_ip() {
  local family="$1" url ip
  for url in https://api64.ipify.org https://icanhazip.com; do
    if ip="$(curl "-$family" --noproxy '*' --max-time 8 -fsSL "$url" 2>/dev/null)" &&
        valid_ip "$ip" "$family"; then
      printf '%s\n' "$ip"
      return
    fi
  done
  printf '未检测到，请检查网络或该协议是否可用\n'
}

choose_domain() {
  read -r -p '请输入证书域名 > ' domain
  [[ "$domain" =~ ^(\*\.)?[a-zA-Z0-9][a-zA-Z0-9.-]*$ && "$domain" != *..* && "$domain" != *. ]] ||
    die '域名格式错误'
  ssl_dir="/etc/nginx/ssl/$domain"

  if [[ -e "$ssl_dir/cert.pem" || -e "$ssl_dir/key.pem" || -e "$ssl_dir/fullchain.pem" ]]; then
    confirm "$domain 已有证书文件，是否重新申请并覆盖？"
  fi
}

issue_certificate() (
  umask 077
  read -r -s -p '请输入 CF_Token（隐藏输入）> ' CF_Token
  printf '\n'
  read -r -p '请输入 CF_Zone_ID > ' CF_Zone_ID
  [[ -n "$CF_Token" && -n "$CF_Zone_ID" ]] || die 'CF_Token 和 CF_Zone_ID 不能为空'
  log "申请 $domain 的证书"
  CF_Token="$CF_Token" CF_Zone_ID="$CF_Zone_ID" "$acme" --issue \
    --server letsencrypt --dns dns_cf -d "$domain" --keylength ec-256 --force

  mkdir -p "$ssl_dir"
  "$acme" --install-cert -d "$domain" --ecc \
    --cert-file "$ssl_dir/cert.pem" \
    --key-file "$ssl_dir/key.pem" \
    --fullchain-file "$ssl_dir/fullchain.pem"
  log "已安装 $ssl_dir/{cert.pem,key.pem,fullchain.pem}"
)

require_root
acme=/root/.acme.sh/acme.sh
if [[ -x "$acme" ]]; then
  confirm '已安装 acme.sh，是否继续申请证书？' || exit 0
fi
choose_domain || exit 0
apt_install ca-certificates cron curl python3
systemctl enable --now cron
if [[ ! -x "$acme" ]]; then
  read -r -p '请输入 acme.sh 注册邮箱 [o@cco.moe] > ' email
  email="${email:-o@cco.moe}"
  [[ "$email" =~ ^[a-zA-Z0-9._%+-]+@[a-zA-Z0-9.-]+$ ]] || die '邮箱格式错误'
  curl -fsSL https://get.acme.sh | sh -s "email=$email"
fi
grep -Eqs "^AUTO_UPGRADE=['\"]?1['\"]?$" "$HOME/.acme.sh/account.conf" || "$acme" --upgrade --auto-upgrade

log "本机公网 IPv4  $(public_ip 4)"
log "本机公网 IPv6  $(public_ip 6)"
log '请在 Cloudflare 放行以上出口 IP 并准备好 DNS 记录，再输入凭据。'
issue_certificate
while confirm '是否为其他域名申请证书？'; do
  if choose_domain; then issue_certificate; fi
done
"$acme" --list
