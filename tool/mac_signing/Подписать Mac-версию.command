#!/bin/zsh
# Постоянная подпись Mac-версии Lumen: дважды щёлкните этот файл в Finder (один раз).
# Находит на этом Mac сертификат «Apple Development» и записывает его команду в
# macos/Runner/Configs/Team.xcconfig (не в git). Сам сертификат и пароли никуда не копируются.
cd "$(dirname "$0")/../.." || exit 1

finish() {
  echo "$2"
  [ -t 0 ] && read -k1 "?Нажмите любую клавишу, чтобы закрыть."
  exit "$1"
}

# Только действующие сертификаты с ключом: строка вида 1) ОТПЕЧАТОК "Apple Development: ...".
NAME="$(security find-identity -v -p codesigning | sed -n 's/.*"\(Apple Development: .*\)"$/\1/p' | head -1)"
if [ -z "$NAME" ]; then
  finish 1 "Сертификат Apple Development не найден. Откройте Xcode → Settings → Accounts, выберите свой Apple ID (или добавьте его кнопкой «+»), нажмите Manage Certificates → «+» → Apple Development. Потом запустите этот файл снова."
fi

# Команда разработчика записана в сертификате в поле OU; в скобках имени стоит другой номер.
TEAM="$(security find-certificate -c "$NAME" -p | openssl x509 -noout -subject -nameopt multiline \
  | sed -n 's/^ *organizationalUnitName *= *//p' | head -1)"
if [[ ! "$TEAM" =~ '^[A-Z0-9]{10}$' ]]; then
  finish 1 "Не получилось узнать команду из сертификата «$NAME»."
fi

cat > macos/Runner/Configs/Team.xcconfig <<CONFIG || finish 1 "Не получилось записать macos/Runner/Configs/Team.xcconfig."
CODE_SIGN_IDENTITY = Apple Development
DEVELOPMENT_TEAM = $TEAM
CONFIG
finish 0 "Готово. Следующие сборки для Mac будут подписаны постоянно: $NAME."
