#!/usr/bin/env bash
set -eu

file="$1"
start="# >>> vps-init: $2 >>>"
end="# <<< vps-init: $2 <<<"
if [[ ! -f "$file" ]]; then
  (( $# == 3 )) || exit 0
  touch "$file"
fi
first="$(grep -nFx "$start" "$file" | cut -d: -f1)"
last="$(grep -nFx "$end" "$file" | cut -d: -f1)"

# 同一名称只能有一对严格匹配的标记。
if [[ -n "$first$last" ]]; then
  if [[ ! "$first" =~ ^[0-9]+$ || ! "$last" =~ ^[0-9]+$ ]] || (( first >= last )); then
    echo "$file 中 $2 的配置标记不完整、重复或顺序错误" >&2
    exit 1
  fi
  body="$(sed -n "$first,$last p" "$file" | sed '1d;$d')"
  if grep -Eq '^# (>>>|<<<) vps-init:' <<< "$body"; then
    echo "$file 中 $2 的配置标记存在嵌套" >&2
    exit 1
  fi
  if (( $# == 2 )); then
    printf '%s\n' "$body"
  else
    sed -i -e "${first}r /dev/stdin" -e "$first,${last}d" "$file" <<< "$start
$3
$end"
  fi
elif (( $# == 3 )); then
  if [[ -s "$file" ]]; then
    [[ -z "$(tail -c 1 "$file")" ]] || echo >> "$file"
    [[ -z "$(tail -n 1 "$file")" ]] || echo >> "$file"
  fi
  printf '%s\n' "$start" "$3" "$end" >> "$file"
fi
