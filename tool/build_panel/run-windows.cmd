@echo off
rem Сборщик Lumen на Windows: держит страницу http://127.0.0.1:8093 и перезапускается после обновления.
chcp 65001 >nul
title Сборщик Lumen
cd /d "%~dp0..\.."
:again
call dart tool\build_panel\build_panel.dart
rem 3 = сборщик уже запущен: второй не нужен.
if %errorlevel%==3 exit /b
timeout /t 5 /nobreak >nul
goto again
