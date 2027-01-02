# bat：Ghostty 使用 Catppuccin Mocha，其他终端使用 GitHub
if [[ "${TERM_PROGRAM:-}" == "ghostty" ]]; then
    export BAT_THEME="Catppuccin Mocha"
else
    export BAT_THEME="GitHub"
fi
