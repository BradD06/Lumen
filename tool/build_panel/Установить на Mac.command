#!/bin/zsh
# Сборщик Lumen на Mac: дважды щёлкните этот файл в Finder (один раз).
# Сборщик будет запускаться сам при входе в систему и ждать кнопок на http://127.0.0.1:8093.
cd "$(dirname "$0")/../.." || exit 1
PROJECT="$PWD"
source ~/.zprofile 2>/dev/null
source ~/.zshrc 2>/dev/null
for d in /opt/homebrew/bin /usr/local/bin "$HOME/development/flutter/bin" "$HOME/flutter/bin" "$HOME/src/flutter/bin"; do
  [ -d "$d" ] && PATH="$PATH:$d"
done
DART="$(command -v dart)"
if [ -z "$DART" ]; then
  echo "Не нашёл Flutter (команду dart). Поставьте Flutter по docs/RUNNING.md и запустите этот файл снова."
  read -k1 "?Нажмите любую клавишу, чтобы закрыть."
  exit 1
fi
LABEL=io.github.bradd06.lumen.builder
PLIST="$HOME/Library/LaunchAgents/$LABEL.plist"
mkdir -p "$HOME/Library/LaunchAgents" "$HOME/Library/Logs"
cat > "$PLIST" <<PL
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
  <key>Label</key><string>$LABEL</string>
  <key>ProgramArguments</key>
  <array><string>$DART</string><string>$PROJECT/tool/build_panel/build_panel.dart</string></array>
  <key>WorkingDirectory</key><string>$PROJECT</string>
  <key>RunAtLoad</key><true/>
  <key>KeepAlive</key><dict><key>SuccessfulExit</key><false/></dict>
  <key>ThrottleInterval</key><integer>10</integer>
  <key>StandardOutPath</key><string>$HOME/Library/Logs/lumen-builder.log</string>
  <key>StandardErrorPath</key><string>$HOME/Library/Logs/lumen-builder.log</string>
</dict>
</plist>
PL
launchctl bootout "gui/$UID/$LABEL" 2>/dev/null
launchctl bootstrap "gui/$UID" "$PLIST" || { echo "Не получилось запустить сборщик."; read -k1 "?Нажмите любую клавишу."; exit 1; }
echo "Сборщик Lumen установлен и будет запускаться сам при входе в систему."
echo "Открываю страницу сборки..."
for _ in {1..30}; do curl -s -o /dev/null http://127.0.0.1:8093/status && break; sleep 1; done
open http://127.0.0.1:8093
echo "Это окно можно закрыть."
