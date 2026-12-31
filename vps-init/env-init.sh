#!/usr/bin/env bash
set -Eeuo pipefail

SCRIPT_DIR="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)"
# shellcheck source=lib/common.sh
source "${SCRIPT_DIR}/lib/common.sh"

require_root
apt_install sudo

install_config "${CONFIG_DIR}/env/term-program.sudoers" /etc/sudoers.d/term-program 0440
visudo -cf /etc/sudoers.d/term-program
log 'sudo 已配置为保留 TERM_PROGRAM'
