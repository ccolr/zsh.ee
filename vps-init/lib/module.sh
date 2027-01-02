#!/usr/bin/env bash

# 直接运行单项脚本时也可独立加载公共函数。
if ! declare -F show_module >/dev/null; then
  source "$(dirname -- "${BASH_SOURCE[0]}")/common.sh"
  require_root
fi
show_module "$1"
