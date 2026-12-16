@echo off
rem ============================================================
rem  Paintball Arena - сборка Windows EXE
rem  Перед запуском укажите путь к консольной версии Godot 4.x
rem  (Godot_v4.x.x-stable_win64.exe.exe / godot.exe) ниже.
rem ============================================================
setlocal

set GODOT_EXE=C:\Godot\Godot_v4.5-stable_win64.exe
set PROJECT_DIR=%~dp0
set OUTPUT_DIR=%PROJECT_DIR%build

if not exist "%GODOT_EXE%" (
    echo [ОШИБКА] Godot не найден: %GODOT_EXE%
    echo Отредактируйте переменную GODOT_EXE в этом файле и укажите
    echo путь к Godot 4.x для Windows.
    pause
    exit /b 1
)

echo Экспорт шаблонов сначала нужно скачать один раз:
echo   Godot ^(редактор^) ^> Manage Export Templates ^> Download and Install.
echo.

if not exist "%OUTPUT_DIR%" mkdir "%OUTPUT_DIR%"

echo Сборка PaintballArena.exe ...
"%GODOT_EXE%" --headless --path "%PROJECT_DIR%" --export-release "Windows Desktop" "%OUTPUT_DIR%\PaintballArena.exe"
if errorlevel 1 (
    echo [ОШИБКА] Сборка не удалась. Проверьте, что скачаны экспортные шаблоны.
    pause
    exit /b 1
)

echo.
echo Готово: %OUTPUT_DIR%\PaintballArena.exe
pause
