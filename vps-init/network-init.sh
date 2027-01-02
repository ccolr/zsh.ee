#!/usr/bin/env bash
set -Eeuo pipefail

source "$(dirname -- "${BASH_SOURCE[0]}")/lib/module.sh" network

apt_install netplan.io systemd-resolved
