@echo off
setlocal
pushd "%~dp0.." || exit /b 1
call "%CD%\tools\dlm-windows-env.cmd"
if errorlevel 1 goto fail
if exist "%DLM_SDK%\lib\std" set "DLM_PATH=%DLM_SDK%\lib"
if defined DLM_PATH (set "DLM_PATH=%CD%\src;%DLM_PATH%") else set "DLM_PATH=%CD%\src"
powershell.exe -NoLogo -NoProfile -ExecutionPolicy Bypass -File "%CD%\tools\build-monolithic-windows.ps1"
if errorlevel 1 goto fail
popd
exit /b 0
:fail
echo Build failed. Existing plug-ins were not changed.
popd
exit /b 1
