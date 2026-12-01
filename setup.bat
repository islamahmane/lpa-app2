@echo off
chcp 65001 >nul
cd /d "%~dp0"
echo === 1/4 Creation du projet Flutter ===
call flutter create --platforms=android --project-name lpa .
echo === 2/4 Installation des paquets ===
call flutter pub add supabase_flutter shared_preferences url_launcher
echo === 3/4 Copie du code de l'application ===
copy /Y lpa_main.dart lib\main.dart
echo === 4/4 Permissions Android ===
powershell -NoProfile -ExecutionPolicy Bypass -File patch_manifest.ps1
echo.
echo Termine. Branche le telephone (USB debugging) puis tape : flutter run
echo Pour creer l'APK : flutter build apk --release
pause
