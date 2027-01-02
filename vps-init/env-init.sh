#!/usr/bin/env bash
set -Eeuo pipefail

source "$(dirname -- "${BASH_SOURCE[0]}")/lib/module.sh" env

apt_install sudo

install_config "${CONFIG_DIR}/env/term-program.sudoers" /etc/sudoers.d/term-program 0440
visudo -cf /etc/sudoers.d/term-program
done_msg 'sudoers 配置已通过语法检查'
