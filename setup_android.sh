#!/usr/bin/env bash
# Создаёт стандартную Android-оболочку Flutter и накладывает кастомные файлы.
set -euo pipefail
PROJECT_DIR="$(cd "$(dirname "$0")" && pwd)"
FLUTTER="${FLUTTER:-$HOME/.tools/flutter/bin/flutter}"

cd "$PROJECT_DIR"
"$FLUTTER" create --platforms=android --project-name moy_sklad --org com.antigem .

cp android_custom/AndroidManifest.xml android/app/src/main/AndroidManifest.xml
mkdir -p android/app/src/main/kotlin/com/antigem/moy_sklad
cp android_custom/MainActivity.kt android/app/src/main/kotlin/com/antigem/moy_sklad/MainActivity.kt
cp android_custom/DownloadChannel.kt android/app/src/main/kotlin/com/antigem/moy_sklad/DownloadChannel.kt

for f in android/app/build.gradle.kts android/app/build.gradle; do
  if [ -f "$f" ]; then
    sed -i '/compileSdk[[:space:]]*=/c\    compileSdk = 36' "$f"
    sed -i '/compileSdkVersion[[:space:]]*=/c\        compileSdkVersion = 36' "$f"
  fi
done

"$FLUTTER" pub get
"$FLUTTER" analyze lib/ --no-fatal-infos --no-fatal-warnings
