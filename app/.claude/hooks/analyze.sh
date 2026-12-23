#!/bin/bash
# Stop: агент закончил — проверяем анализатором всё приложение.
#
# Не после каждой правки: посреди изменения из нескольких файлов код
# закономерно не собирается, и агент чинил бы ложные ошибки.
set -euo pipefail

# Агент уже продолжил работу из-за этого hook: второй раз не держим,
# иначе неисправимая ошибка зациклит его.
[ "$(jq -r '.stop_hook_active // false')" = "true" ] && exit 0

cd "$(dirname "$0")/../.."
# Dart не меняли — нечего проверять.
[ -n "$(git status --porcelain -- '*.dart' pubspec.yaml analysis_options.yaml)" ] || exit 0

if ! out="$(fvm flutter analyze 2>&1)"; then
  # Код 2 возвращает агента к работе, stderr — причина.
  printf 'flutter analyze нашёл ошибки, исправь их:\n%s\n' "$out" >&2
  exit 2
fi
