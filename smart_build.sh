#!/bin/sh
# Обёртка над общим сборщиком (push в GitHub Actions и скачивание APK).
# Без локального Flutter анализ выполняется только в CI.
cd "$(dirname "$0")" || exit 1
command -v flutter >/dev/null 2>&1 || set -- "$@" --no-analyze
exec sh "$HOME/agent_core/tools/smart_build.sh" "$@"
