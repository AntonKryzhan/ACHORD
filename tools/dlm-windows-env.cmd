@echo off
if not defined DLM_SDK set "DLM_SDK=%~dp0..\..\DLM-OUT"
set "DLM_EXE=%DLM_SDK%\bin\dlm.exe"
if not exist "%DLM_EXE%" for %%F in (dlm.exe) do set "DLM_EXE=%%~$PATH:F"
if not defined DLM_EXE (
  echo ERROR: dlm.exe missing. Set DLM_SDK or place DLM-OUT beside this project.
  exit /b 1
)
if not defined CC if exist "%DLM_SDK%\toolchain\mingw64\bin\gcc.exe" set "CC=%DLM_SDK%\toolchain\mingw64\bin\gcc.exe"
if not defined CC for %%F in (gcc.exe) do set "CC=%%~$PATH:F"
if not defined CC (
  echo ERROR: MinGW-w64 GCC missing. Set CC to its gcc.exe or add its bin directory to PATH.
  exit /b 1
)
exit /b 0
