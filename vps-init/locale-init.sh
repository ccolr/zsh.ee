#!/usr/bin/env bash
set -Eeuo pipefail

source "$(dirname -- "${BASH_SOURCE[0]}")/lib/module.sh" locale

apt_install locales tzdata
if ! locale -a | grep -ix 'en_US.utf8' >/dev/null; then
  sed -i 's/^# *en_US.UTF-8 UTF-8/en_US.UTF-8 UTF-8/' /etc/locale.gen
  grep -qx 'en_US.UTF-8 UTF-8' /etc/locale.gen || echo 'en_US.UTF-8 UTF-8' >> /etc/locale.gen
  locale-gen
fi
grep -Eqs '^LANG="?en_US\.UTF-8"?$' /etc/default/locale /etc/locale.conf || update-locale LANG=en_US.UTF-8
export LANG=en_US.UTF-8
[[ "$(timedatectl show -p Timezone --value)" == America/Los_Angeles ]] || timedatectl set-timezone America/Los_Angeles
timedatectl
date
