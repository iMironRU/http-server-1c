@echo off
REM ============================================================
REM Запуск smoke-тестов Vanessa Automation для http_HTTPСервер
REM Использование: tests\run_vanessa.cmd
REM
REM Перед запуском:
REM   1. УТ 11.5 с загруженным http_HTTPСервер-0.3.7.cfe (или новее)
REM   2. Vanessa-Automation-single.epf в той же папке (или путь в PATHVA)
REM   3. Path1C — путь к платформе 1С (по умолчанию ищет 8.3.27)
REM   4. PathBase — путь к файловой ИБ
REM ============================================================
chcp 65001 >nul
setlocal enabledelayedexpansion

REM === Настройки (правь под себя) ===
set "Path1C=C:\Program Files\1cv8\8.3.27.2130\bin\1cv8.exe"
set "PathBase=C:\Bases\tmp_trade_001"
set "User=Администратор"
set "Pass="

REM Vanessa
set "PathVA=%~dp0..\inbox\vanessa\vanessa-automation-single.epf"
if not exist "!PathVA!" set "PathVA=%~dp0vanessa-automation-single.epf"
if not exist "!PathVA!" (
    echo [ERR] Vanessa Automation не найдена. Скачайте vanessa-automation-single.epf
    echo       с https://github.com/Pr-Mex/vanessa-automation/releases и положите рядом.
    exit /b 1
)

REM Каталог feature-файлов
set "PathFeatures=%~dp0features"
set "PathOutput=%~dp0output"
if not exist "!PathOutput!" mkdir "!PathOutput!"

echo === Запуск Vanessa Automation ===
echo Path1C       = !Path1C!
echo PathBase     = !PathBase!
echo PathVA       = !PathVA!
echo PathFeatures = !PathFeatures!
echo PathOutput   = !PathOutput!
echo.

REM Параметры запуска Vanessa передаются через /C
set "VParams=СтартСоВходящимиПараметрами;"
set "VParams=!VParams!ИмяКаталогаПроекта=!PathFeatures!;"
set "VParams=!VParams!КаталогОтчетов=!PathOutput!;"
set "VParams=!VParams!ВыполнитьСценарии=Да;"
set "VParams=!VParams!ЗакрытьПослеВыполнения=Да;"
set "VParams=!VParams!ФорматОтчета=JUnit;"

"!Path1C!" ENTERPRISE ^
    /F"!PathBase!" ^
    /N"!User!" /P"!Pass!" ^
    /DisableStartupMessages ^
    /Execute"!PathVA!" ^
    /C "!VParams!"

if errorlevel 1 (
    echo [FAIL] Vanessa завершилась с ошибкой
    exit /b 1
)

echo.
echo === Готово. Отчёты в !PathOutput! ===
dir /b "!PathOutput!\*.xml" 2>nul
endlocal
