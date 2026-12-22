#!/bin/bash
# PostToolUse: форматирует .dart-файл приложения, который изменил агент.
set -euo pipefail

app="$(cd "$(dirname "$0")/../.." && pwd)"
file="$(jq -r '.tool_input.file_path // empty')"

case "$file" in
  "$app"/lib/*.dart | "$app"/test/*.dart) ;;
  *) exit 0 ;;
esac
[ -f "$file" ] || exit 0

cd "$app"
# Код 2 показывает stderr агенту: например, файл не разобрать из-за опечатки.
fvm dart format "$file" >/dev/null || exit 2
