#!/bin/zsh
# -*- coding: utf-8-with-bom -*-
set -euo pipefail

# ✅ Включение режима отладки
DEBUG=false
if [[ "${1:-}" == "-X" ]]; then
  DEBUG=true
fi

# ✅ Получение текущей даты и времени
NOW=$(date +"%Y.%m.%d %H:%M:%S")

# ✅ Получение имени хоста
HOSTNAME=$(scutil --get LocalHostName 2>/dev/null || hostname)

# ✅ Финальный формат версии
VERSION_STRING="$NOW at Host: $HOSTNAME"

# ✅ Определение пути к целевому файлу
SCRIPT_DIR="$(cd -- "$(dirname "$0")" && pwd)"
PROJECT_DIR="$(cd -- "$SCRIPT_DIR/.." && pwd)"
if [[ -e "$PROJECT_DIR/.git" ]]; then
    zsh "$SCRIPT_DIR/check_repositories.zsh" --quick --repair || print -u2 "[Git] Review repository warnings above."
fi
TARGET_DIR="$PROJECT_DIR/GUI/Resources"
TARGET_FILE="${TARGET_DIR}/curr_version.asc"
RELEASE_DATE_FILE="${TARGET_DIR}/release_date.asc"
PBXPROJ="$PROJECT_DIR/MiMiNavigator.xcodeproj/project.pbxproj"

# ✅ Получение версии из RELEASE_VERSION or git tag (e.g. "v0.9.7" → "0.9.7")
GIT=/usr/bin/git
if [[ -n "${RELEASE_VERSION:-}" ]]; then
    GIT_VERSION="${RELEASE_VERSION#v}"
elif TAG=$($GIT -C "$PROJECT_DIR" describe --tags --abbrev=0 2>/dev/null); then
    GIT_VERSION="${TAG#v}"
else
    GIT_VERSION="0.0.0"
fi

# Use the documented release date for published versions and today's date for development builds.
RELEASE_HEADER="## [${GIT_VERSION}] - "
RELEASE_DATE=$(awk -v header="${RELEASE_HEADER}" 'index($0, header) == 1 { date = substr($0, length(header) + 1); sub(/\r$/, "", date); print date; exit }' "${PROJECT_DIR}/CHANGELOG.md")
if [[ -n "${RELEASE_DATE}" && ! "${RELEASE_DATE}" =~ '^[0-9]{4}-[0-9]{2}-[0-9]{2}$' ]]; then
    echo "❌ ERROR: CHANGELOG.md has an invalid release date for ${GIT_VERSION}: ${RELEASE_DATE}." >&2
    exit 3
fi
if [[ -z "${RELEASE_DATE}" ]]; then
    if [[ -n "${RELEASE_VERSION:-}" ]]; then
        echo "❌ ERROR: CHANGELOG.md has no release date for ${GIT_VERSION}." >&2
        exit 3
    fi
    RELEASE_DATE=$(date +"%Y.%m.%d")
else
    RELEASE_DATE=${RELEASE_DATE//-/.}
fi

# ✅ Диагностика
echo "👣 Script started"
echo "📂 Script directory: $SCRIPT_DIR"
echo "📄 Target file: $TARGET_FILE"
echo "🕒 Generated VERSION: $VERSION_STRING"
echo "🏷️  Git tag version: $GIT_VERSION"

# ✅ Создание директории при необходимости
mkdir -p "$TARGET_DIR"

# ✅ Проверка возможности записи
if ! touch "$TARGET_FILE" 2>/dev/null; then
  echo "❌ ERROR: Cannot write to $TARGET_FILE. Check permissions." >&2
  exit 1
fi

# ✅ Запись строки версии в файл
echo "$VERSION_STRING" > "$TARGET_FILE"
echo "$RELEASE_DATE" > "$RELEASE_DATE_FILE"

# ✅ Проверка, что файл не пуст
if [[ ! -s "$TARGET_FILE" ]]; then
  echo "❌ ERROR: $TARGET_FILE is empty after write!" >&2
  exit 2
fi

# ✅ Обновление MARKETING_VERSION в pbxproj из git tag
if [[ -f "$PBXPROJ" ]]; then
  sed -i '' "s/MARKETING_VERSION = [^;]*/MARKETING_VERSION = ${GIT_VERSION}/" "$PBXPROJ"
  echo "📋 Updated MARKETING_VERSION → $GIT_VERSION"
  if [[ -n "${RELEASE_BUILD:-}" ]]; then
    if [[ ! "${RELEASE_BUILD}" =~ '^[0-9]+$' ]]; then
      echo "❌ ERROR: RELEASE_BUILD must be an integer." >&2
      exit 3
    fi
    sed -i '' "s/CURRENT_PROJECT_VERSION = [^;]*/CURRENT_PROJECT_VERSION = ${RELEASE_BUILD}/" "$PBXPROJ"
    echo "🔢 Updated CURRENT_PROJECT_VERSION → $RELEASE_BUILD"
  fi
fi

# ✅ Финальное сообщение
if $DEBUG; then
  echo "📦 Wrote version to $TARGET_FILE:"
  echo "$VERSION_STRING"
else
  echo "✅ Updated version: $GIT_VERSION ($VERSION_STRING)"
fi
