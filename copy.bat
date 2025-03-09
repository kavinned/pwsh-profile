@echo off

:: Copy VS Code settings
copy "C:\Users\User\Documents\PowerShell\Microsoft.PowerShell_profile.ps1" "."
xcopy "C:\Users\User\Documents\PowerShell\Scripts" "./Scripts" /E /I /H /Y


echo Profile copied successfully!

echo.

git diff

set /p pushit=Do you want to push to GitHub? (y/n):
if /i "%pushit%" neq "y" goto :eof

git add .
git commit -m 'sync'
git push

echo.

echo Pushed to GitHub successfully!

pause