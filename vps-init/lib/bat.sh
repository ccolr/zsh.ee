#!/usr/bin/env bash

apt_install bat
if [[ ! /usr/local/bin/bat -ef "$(command -v batcat)" ]]; then
  ln -sfn "$(command -v batcat)" /usr/local/bin/bat
fi
