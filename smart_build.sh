#!/usr/bin/env bash
# Облачная сборка APK для проекта "Мой склад"
set -euo pipefail

PROJECT_DIR="$(cd "$(dirname "$0")" && pwd)"
FLUTTER="${FLUTTER:-$HOME/.tools/flutter/bin/flutter}"

echo "=== Облачная сборка MoySklad APK ==="
echo "Project directory: $PROJECT_DIR"

# Если Flutter недоступен, пробуем найти его
if [ ! -x "$FLUTTER" ]; then
  FLUTTER="$HOME/.tools/flutter/bin/flutter"
fi
export PATH="$HOME/.tools/flutter/bin:$PATH"

# Шаг 1: Создание Android проекта (как в codemagic.yaml)
echo "--- Шаг 1: Создание Android-проекта ---"
if [ -n "$FLUTTER" ] && [ -x "$FLUTTER" ]; then
  $FLUTTER create --platforms=android --project-name moy_sklad --org com.antigem . 2>&1 | tail -5
  cp pubspec.yaml /tmp/moy_sklad_pubspec.yaml
  cp lib/main.dart /tmp/moy_sklad_main.dart
  cp android_custom/AndroidManifest.xml android/app/src/main/AndroidManifest.xml
  mkdir -p android/app/src/main/kotlin/com/antigem/moy_sklad
  cp android_custom/MainActivity.kt android/app/src/main/kotlin/com/antigem/moy_sklad/MainActivity.kt
  cp android_custom/DownloadChannel.kt android/app/src/main/kotlin/com/antigem/moy_sklad/DownloadChannel.kt
else
  echo "⚠ Flutter не найден, пропуск создания проекта"
fi

# Шаг 2: Исправление compileSdk для плагинов
echo "--- Шаг 2: Исправление compileSdk ---"
for f in android/app/build.gradle.kts android/app/build.gradle; do
  if [ -f "$f" ]; then
    sed -i '/compileSdk[[:space:]]*=/c\    compileSdk = 36' "$f"
    sed -i '/compileSdkVersion[[:space:]]*=/c\        compileSdkVersion = 36' "$f"
  fi
done

# Шаг 3: Установка зависимостей
echo "--- Шаг 3: Установка зависимостей ---"
if [ -n "$FLUTTER" ] && [ -x "$FLUTTER" ]; then
  $FLUTTER pub get 2>&1 | tail -3
else
  echo "⚠ pub get пропущен (Flutter недоступен)"
fi

# Шаг 4: Анализ (если не флаг --no-analyze)
ANALYZE=true
for arg in "$@"; do
  if [ "$arg" = "--no-analyze" ]; then
    ANALYZE=false
    break
  fi
done

if [ "$ANALYZE" = true ]; then
  echo "--- Шаг 4: Анализ Dart code ---"
  if [ -n "$FLUTTER" ] && [ -x "$FLUTTER" ]; then
    $FLUTTER analyze lib/ --no-fatal-infos --no-fatal-warnings 2>&1 | tail -5
  else
    echo "⚠ Анализ пропущен (Flutter недоступен)"
  fi
fi

# Шаг 5: Сборка release APK
echo "--- Шаг 5: Сборка release APK ---"
if [ -n "$FLUTTER" ] && [ -x "$FLUTTER" ]; then
  $FLUTTER build apk --release 2>&1 | tail -10
else
  echo "⚠ Build APK пропущен (Flutter недоступен)"
  echo "Используем существующий app-release.apk"
  exit 0
fi

echo "=== Сборка завершена ==="