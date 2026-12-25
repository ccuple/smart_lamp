@echo off
chcp 65001 >nul
setlocal enabledelayedexpansion

set REPO=ccuple/smart_lamp

:: 1. Зчитуємо версію з pubspec.yaml
for /f "tokens=2 delims=:+" %%a in ('findstr "^version:" pubspec.yaml') do set APP_VER=%%a
set APP_VER=%APP_VER: =%
set APP_VER_UNDERSCORE=%APP_VER:.=_%
set TAG=v%APP_VER%

echo Збірка APK версії %TAG%...
call flutter build apk --release
if %errorlevel% neq 0 (
    echo Помилка під час збірки APK!
    pause
    exit /b 1
)

set DEFAULT_APK=build\app\outputs\flutter-apk\app-release.apk
set FALLBACK_APK=build\app\outputs\apk\release\app-release.apk
set APK_PATH=build\app\outputs\apk\release\SmartLamp_v%APP_VER%.apk

if not exist "build\app\outputs\apk\release" mkdir "build\app\outputs\apk\release"
if exist "%DEFAULT_APK%" (
    copy /y "%DEFAULT_APK%" "%APK_PATH%" >nul
) else if exist "%FALLBACK_APK%" (
    copy /y "%FALLBACK_APK%" "%APK_PATH%" >nul
)

if not exist "%APK_PATH%" (
    echo Помилка: файл %APK_PATH% не знайдено!
    pause
    exit /b 1
)

echo Файл %APK_PATH% успішно створено!

echo Збірка AAB (Google Play) версії %TAG%...
call flutter build appbundle --release
if %errorlevel% neq 0 (
    echo Помилка під час збірки AAB!
    pause
    exit /b 1
)

set DEFAULT_AAB=build\app\outputs\bundle\release\app-release.aab
set AAB_PATH=build\app\outputs\bundle\release\SmartLamp_v%APP_VER%.aab

if exist "%DEFAULT_AAB%" (
    copy /y "%DEFAULT_AAB%" "%AAB_PATH%" >nul
)

if not exist "%AAB_PATH%" (
    echo Помилка: файл %AAB_PATH% не знайдено!
    pause
    exit /b 1
)

echo Файл %AAB_PATH% успішно створено!

:: 2. Збираємо список файлів для GitHub Release (APK + AAB + опціонально version.txt і .ino.bin)
set FILES="%APK_PATH%" "%AAB_PATH%"

set VER_TXT=
if exist "firmware\version.txt" set VER_TXT=firmware\version.txt
if not defined VER_TXT if exist "version.txt" set VER_TXT=version.txt
if defined VER_TXT (
    echo Знайдено файл версії: !VER_TXT!
    set FILES=!FILES! "!VER_TXT!"
)

set FW_NAME=LampNight_v%APP_VER_UNDERSCORE%.ino.bin
set FW_BIN=
if exist "firmware\%FW_NAME%" set FW_BIN=firmware\%FW_NAME%
if not defined FW_BIN if exist "%FW_NAME%" set FW_BIN=%FW_NAME%
if defined FW_BIN (
    echo Знайдено прошивку: !FW_BIN!
    set FILES=!FILES! "!FW_BIN!"
)

:: Вимикаємо HTTP/2 у Go-клієнті (часто рятує від HTTP 408 при завантаженні великих файлів)
set GODEBUG=http2client=0

:: 3. Перевіряємо, чи існує реліз; якщо ні — створюємо разом із файлами та перевіряємо повторно
gh release view "%TAG%" --repo %REPO% >nul 2>&1
if %errorlevel% neq 0 (
    echo Реліз %TAG% не знайдено — створюю новий...
    gh release create "%TAG%" %FILES% --repo %REPO% --title "Smart Lamp %TAG%" --notes "Release %TAG%"
    if !errorlevel! equ 0 (
        echo Реліз %TAG% створено і файли завантажено!
        goto :DONE
    )
    gh release view "%TAG%" --repo %REPO% >nul 2>&1
    if !errorlevel! neq 0 (
        echo Не вдалося створити реліз %TAG%!
        pause
        exit /b 1
    )
)

set MAX_RETRIES=3
set ATTEMPT=1

:UPLOAD_LOOP
echo Відправка в GitHub Release %TAG% (спроба %ATTEMPT% з %MAX_RETRIES%)...
gh release upload "%TAG%" %FILES% --repo %REPO% --clobber

if %errorlevel% equ 0 (
    echo Успішно завантажено на GitHub!
    goto :DONE
)

if %ATTEMPT% lss %MAX_RETRIES% (
    set /a ATTEMPT+=1
    echo Помилка завантаження. Повтор через 5 секунд...
    timeout /t 5 /nobreak >nul
    goto :UPLOAD_LOOP
) else (
    echo Не вдалося завантажити файли після %MAX_RETRIES% спроб.
    pause
    exit /b 1
)

:DONE
echo Готово!
echo   APK: %APK_PATH%
echo   AAB: %AAB_PATH%
pause
