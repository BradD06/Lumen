#!/bin/zsh
# Дважды щёлкните в Finder: соберёт Lumen для App Store и Google Play и откроет папку с файлами.
cd "$(dirname "$0")/../.." || exit 1
source ~/.zprofile 2>/dev/null
source ~/.zshrc 2>/dev/null
for d in /opt/homebrew/bin /usr/local/bin "$HOME/development/flutter/bin" "$HOME/flutter/bin" "$HOME/src/flutter/bin"; do
  [ -d "$d" ] && PATH="$PATH:$d"
done
export PATH
if tool/release/build_stores.sh; then
  open "$HOME/Desktop/Lumen для магазинов"
  echo "Готово. Файлы в папке «Lumen для магазинов» на рабочем столе."
else
  echo "Не получилось. Пришлите текст из этого окна в чат."
fi
read -k1 "?Нажмите любую клавишу, чтобы закрыть."
