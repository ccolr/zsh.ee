#!/usr/bin/env bash
set -eu

file="$1"
start="# >>> vps-init: $2 >>>"
end="# <<< vps-init: $2 <<<"
touch "$file"
if grep -Fxq "$start" "$file"; then
  grep -Fxq "$end" "$file" || { echo "$file 中 $2 配置块未闭合" >&2; exit 1; }
  sed -i -e "/^$start\$/r /dev/stdin" -e "/^$start\$/,/^$end\$/d" "$file" <<< "$start
$3
$end"
else
  if [[ -s "$file" ]]; then
    [[ -z "$(tail -c 1 "$file")" ]] || echo >> "$file"
    [[ -z "$(tail -n 1 "$file")" ]] || echo >> "$file"
  fi
  printf '%s\n' "$start" "$3" "$end" >> "$file"
fi
