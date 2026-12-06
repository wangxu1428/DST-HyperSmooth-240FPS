@echo off
chcp 65001 >nul
title DST HyperSmooth / HyperCore Installer
set "HS_DIR=%~dp0"
rem ---------------------------------------------------------------------------
rem English-named launcher: delegates to the full bilingual script body.
rem  - HS_DRY_RUN=1 (or passing --dry-run) => non-destructive preview, no writes.
rem  - Works for client dinput8.dll + server iphlpapi.dll coexistence in one bin64.
rem ---------------------------------------------------------------------------
if /I "%~1"=="--dry-run"  set "HS_DRY_RUN=1"
if /I "%~1"=="-dry-run"   set "HS_DRY_RUN=1"
if /I "%~1"=="--dryrun"   set "HS_DRY_RUN=1"
powershell -NoProfile -ExecutionPolicy Bypass -Command "$t=Join-Path $env:HS_DIR ([string]::Concat([char]0x4E00,[char]0x952E,[char]0x5B89,[char]0x88C5,[char]0x4E0E,[char]0x66F4,[char]0x65B0,'.bat')); if(-not (Test-Path -LiteralPath $t)){ Write-Host '[ERROR] 一键安装与更新.bat not found next to this launcher.' -ForegroundColor Red; exit 2 }; $env:HS_SELF=$t; $c=[IO.File]::ReadAllText($t,[Text.Encoding]::UTF8); $m='#===PS_'+'START==='; $i=$c.IndexOf($m); if($i -lt 0){ Write-Host '[ERROR] PS body marker missing in 一键安装与更新.bat.' -ForegroundColor Red; exit 3 }; &([scriptblock]::Create($c.Substring($i)))"
exit /b %ERRORLEVEL%
