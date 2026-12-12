@echo off
setlocal EnableExtensions
cd /d "%~dp0"
call tools\dlm-windows-env.cmd
if errorlevel 1 exit /b 1
if exist "%DLM_SDK%\lib\std" set "DLM_PATH=%DLM_SDK%\lib"
if defined DLM_PATH (set "DLM_PATH=%CD%\src;%DLM_PATH%") else set "DLM_PATH=%CD%\src"
"%DLM_EXE%" --version
if errorlevel 1 exit /b 1
if not exist "dist\windows-x86_64" mkdir "dist\windows-x86_64"
"%DLM_EXE%" check "src\live_core.dlm" --allow-unsafe
if errorlevel 1 exit /b 1
"%DLM_EXE%" build "src\live_core.dlm" --allow-unsafe --target sharedlib --cpu auto --cflag -static -o "dist\windows-x86_64\CHORDlike-LIVE-DLM.dll"
if errorlevel 1 exit /b 1
echo Native DLM LIVE processing library built.
echo This DLL is NOT a VST3 bundle and must not be renamed to .vst3.
