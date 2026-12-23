#!/bin/bash
# Сборки для магазинов: Google Play (.aab) и App Store (.ipa). Что и как — docs/RELEASE.md.
#   build_stores.sh [android] [ios]     без слов — обе
# Ключ Google Play создаётся один раз и лежит вне проекта (LUMEN_KEYS, по умолчанию ~/LumenKeys).
set -euo pipefail
cd "$(dirname "$0")/../.."

KEYS="${LUMEN_KEYS:-$HOME/LumenKeys}"
OUT="${LUMEN_OUT:-$HOME/Desktop/Lumen для магазинов}"
WANT="${*:-android ios}"
mkdir -p "$OUT"

# Номер сборки обязан расти с каждой загрузкой в магазин: берём число изменений в проекте.
if [ "$(git rev-parse --is-shallow-repository)" = true ]; then git fetch --unshallow -q; fi
NUMBER="${LUMEN_BUILD_NUMBER:-$(git rev-list --count HEAD)}"
VERSION="$(sed -n 's/^version: *\([0-9.]*\).*/\1/p' pubspec.yaml)"
echo "Lumen $VERSION, сборка $NUMBER"

DEFINES=()
[ -f google_sync.json ] && DEFINES+=("--dart-define-from-file=google_sync.json")

flutter pub get

find_keytool() {
  local k
  for k in "${JAVA_HOME:-/нет}/bin/keytool" \
    "/Applications/Android Studio.app/Contents/jbr/Contents/Home/bin/keytool" \
    "$(command -v keytool || true)"; do
    if [ -x "$k" ] && "$k" -help >/dev/null 2>&1; then echo "$k"; return; fi
  done
  echo "Не нашёл keytool: установите Android Studio (docs/RUNNING.md)" >&2
  return 1
}

if [[ " $WANT " == *" android "* ]]; then
  KEYTOOL="$(find_keytool)"
  if [ ! -f "$KEYS/key.properties" ]; then
    if [ -f "$KEYS/lumen-upload.jks" ]; then
      echo "В $KEYS есть ключ, но нет key.properties с паролем. Верните файл из копии." >&2
      exit 1
    fi
    echo "Создаю ключ для Google Play в $KEYS"
    mkdir -p "$KEYS"
    chmod 700 "$KEYS"
    PASSWORD="$(openssl rand -hex 16)"
    LUMEN_STORE_PASSWORD="$PASSWORD" "$KEYTOOL" -genkeypair -keystore "$KEYS/lumen-upload.jks" \
      -alias upload -keyalg RSA -keysize 4096 -validity 10000 -dname "CN=Lumen" \
      -storepass:env LUMEN_STORE_PASSWORD -keypass:env LUMEN_STORE_PASSWORD
    (umask 077; cat > "$KEYS/key.properties" <<PROPS
storeFile=$KEYS/lumen-upload.jks
storePassword=$PASSWORD
keyAlias=upload
keyPassword=$PASSWORD
PROPS
    )
    echo "ВАЖНО: сохраните копию папки $KEYS (флешка или менеджер паролей)."
  fi
  LUMEN_ANDROID_KEYS="$KEYS/key.properties" flutter build appbundle --release \
    --build-number="$NUMBER" ${DEFINES[@]+"${DEFINES[@]}"}
  AAB=build/app/outputs/bundle/release/app-release.aab
  # Отладочную подпись Google Play не примет: проверяем до загрузки.
  if ! "$KEYTOOL" -printcert -jarfile "$AAB" | grep -q "CN=Lumen"; then
    echo "Файл подписан не тем ключом" >&2
    exit 1
  fi
  cp "$AAB" "$OUT/Lumen-$VERSION-$NUMBER.aab"
  echo "Готово: $OUT/Lumen-$VERSION-$NUMBER.aab"
fi

if [[ " $WANT " == *" ios "* ]]; then
  if [ ! -f ios/Flutter/Team.xcconfig ]; then
    echo "Нужен Team ID платного аккаунта Apple Developer (10 букв и цифр):"
    echo "https://developer.apple.com/account → Membership details."
    read -r -p "Team ID (Enter — пропустить App Store): " TEAM
    if [ -z "$TEAM" ]; then echo "App Store пропущен."; exit 0; fi
    [[ "$TEAM" =~ ^[A-Z0-9]{10}$ ]] || { echo "Это не похоже на Team ID" >&2; exit 1; }
    echo "DEVELOPMENT_TEAM = $TEAM" > ios/Flutter/Team.xcconfig
  fi
  # Без LUMEN_GIFT_KEYS: свои ключи в приложении App Store не пропускает (правило 3.1.1).
  flutter build ipa --release --build-number="$NUMBER" --export-method app-store \
    ${DEFINES[@]+"${DEFINES[@]}"}
  cp build/ios/ipa/*.ipa "$OUT/Lumen-$VERSION-$NUMBER.ipa"
  echo "Готово: $OUT/Lumen-$VERSION-$NUMBER.ipa"
fi
