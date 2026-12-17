@echo off
chcp 65001 >nul
rem Сборщик Lumen на Windows: дважды щёлкните этот файл (один раз).
rem Сборщик будет запускаться сам при входе в Windows (свёрнутое окно «Сборщик Lumen»).
cd /d "%~dp0..\.."
where dart >nul 2>nul || (
  echo Не нашёл Flutter ^(команду dart^). Поставьте Flutter по docs\RUNNING.md и запустите этот файл снова.
  pause
  exit /b 1
)
set "STARTUP=%APPDATA%\Microsoft\Windows\Start Menu\Programs\Startup"
> "%STARTUP%\lumen-builder.cmd" echo @start "Lumen" /min cmd /c "%CD%\tool\build_panel\run-windows.cmd"
start "Lumen" /min cmd /c "%CD%\tool\build_panel\run-windows.cmd"
echo Сборщик Lumen установлен и будет запускаться сам при входе в Windows.
timeout /t 8 /nobreak >nul
start "" http://127.0.0.1:8093
echo Это окно можно закрыть.
pause
