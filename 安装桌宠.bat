@echo off
chcp 65001 >nul
setlocal enabledelayedexpansion
title 豆包桌宠 · 一键安装

echo.
echo   ===============================================
echo    豆包桌宠 一键安装
echo    正在下载，请稍等（约 16 MB，别关这个窗口）
echo   ===============================================
echo.

set "ZIP=%TEMP%\doubao-desktop-pet.zip"
set "WORK=%TEMP%\doubao-pet-install"
if "%PET_TARGET%"=="" (
  set "TARGET=%USERPROFILE%\Desktop\豆包桌宠"
) else (
  set "TARGET=%PET_TARGET%"
)

if exist "%ZIP%" del /f /q "%ZIP%"
if exist "%WORK%" rd /s /q "%WORK%"
md "%WORK%" >nul 2>&1

set "OK="
for %%U in (
  "https://github.com/jidangao556/doubao-desktop-pet/releases/download/v1.0/doubao-desktop-pet-v1.0.zip"
  "https://gh-proxy.com/https://github.com/jidangao556/doubao-desktop-pet/releases/download/v1.0/doubao-desktop-pet-v1.0.zip"
  "https://ghproxy.net/https://github.com/jidangao556/doubao-desktop-pet/releases/download/v1.0/doubao-desktop-pet-v1.0.zip"
) do (
  if not defined OK (
    echo   尝试下载: %%~U
    curl.exe -L -s -S --connect-timeout 10 -m 300 -o "%ZIP%" %%~U 2>nul
    if exist "%ZIP%" (
      for %%S in ("%ZIP%") do if %%~zS GTR 1000000 set "OK=1"
    )
  )
)

if not defined OK (
  echo.
  echo   [下载失败] 网络连不上 GitHub。
  echo   解决办法：让发给你的人把 zip 直接传给你，解压后双击「启动桌宠.vbs」即可。
  echo.
  pause
  exit /b 1
)

echo.
echo   下载完成，正在解压...
powershell -NoProfile -ExecutionPolicy Bypass -Command ^
  "Expand-Archive -LiteralPath '%ZIP%' -DestinationPath '%WORK%' -Force; " ^
  "$src = Get-ChildItem -LiteralPath '%WORK%' -Directory | Select-Object -First 1; " ^
  "if (Test-Path -LiteralPath '%TARGET%') { " ^
  "  Get-ChildItem -LiteralPath $src.FullName -Force | ForEach-Object { Copy-Item -LiteralPath $_.FullName -Destination '%TARGET%' -Recurse -Force }; " ^
  "} else { New-Item -ItemType Directory -Path (Split-Path '%TARGET%') -Force | Out-Null; Copy-Item -LiteralPath $src.FullName -Destination '%TARGET%' -Recurse -Force }; " ^
  "Write-Host '  已安装到: %TARGET%'"

echo   正在创建桌面快捷方式...
powershell -NoProfile -ExecutionPolicy Bypass -Command ^
  "$ws = New-Object -ComObject WScript.Shell; " ^
  "$lnk = $ws.CreateShortcut((Join-Path ([Environment]::GetFolderPath('Desktop')) '豆包桌宠.lnk')); " ^
  "$lnk.TargetPath = '%WINDIR%\System32\wscript.exe'; " ^
  "$lnk.Arguments = '\"%TARGET%\启动桌宠.vbs\"'; " ^
  "$lnk.WorkingDirectory = '%TARGET%'; " ^
  "$lnk.IconLocation = '%TARGET%\assets\pet.ico,0'; " ^
  "$lnk.Description = '豆包桌宠'; " ^
  "$lnk.Save()"

echo   正在启动桌宠...
if exist "%TARGET%\启动桌宠.vbs" start "" wscript.exe "%TARGET%\启动桌宠.vbs"

if exist "%ZIP%" del /f /q "%ZIP%"
if exist "%WORK%" rd /s /q "%WORK%"

echo.
echo   ===============================================
echo    装好了！桌面上已经有「豆包桌宠」图标。
echo    玩法：拖动它、点它说话、右键换造型/换声音。
echo    详细说明: %TARGET%\使用说明.txt
echo   ===============================================
echo.
timeout /t 6 >nul
exit /b 0
