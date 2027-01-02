#!/usr/bin/env bash

# 独立运行模块时自行初始化。从菜单进入时沿用入口已加载的环境。
if [[ "${BASH_SOURCE[1]}" == "$0" ]]; then
  source "$SCRIPT_DIR/lib/common.sh"
  require_root
fi
show_module "${BASH_SOURCE[1]##*/}"
