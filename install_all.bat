@echo off
chcp 65001 >nul
cd /d "%~dp0"
set "GB=%ProgramFiles%\Git\bin\bash.exe"
if not exist "%GB%" set "GB=%ProgramFiles(x86)%\Git\bin\bash.exe"
if not exist "%GB%" set "GB=%LocalAppData%\Programs\Git\bin\bash.exe"
if not exist "%GB%" (
  echo Git Bash not found
  pause
  exit /b
)
if exist install_all.sh (
  "%GB%" install_all.sh
) else (
  "%GB%" -c "curl -sL https://raw.githubusercontent.com/sonjeawon/aimacro/main/install_all.sh | bash"
)
pause
